import { ExecutionContext, INestApplication, ValidationPipe, VersioningType } from '@nestjs/common';
import { MODULE_METADATA } from '@nestjs/common/constants';
import { AuthGuard } from '@nestjs/passport';
import { Test } from '@nestjs/testing';
import { AppointmentService } from '@modules/appointment/application/use-cases/appointment.service';
import { AppointmentController } from '@modules/appointment/presentation/controllers/appointment.controller';
import { DoctorService } from '@modules/doctor/application/use-cases/doctor.service';
import { DoctorModule } from '@modules/doctor/doctor.module';
import { DoctorController } from '@modules/doctor/presentation/controllers/doctor.controller';
import { PetService } from '@modules/pet/application/use-cases/pet.service';
import { PetModule } from '@modules/pet/pet.module';
import { DoctorPetController } from '@modules/pet/presentation/controllers/doctor-pet.controller';

describe('Veterinary and appointment HTTP route registration', () => {
  let app: INestApplication;
  let base: string;
  const getPets = jest.fn().mockResolvedValue({ data: [], total: 0, page: 1, limit: 20 });
  const getOwners = jest.fn().mockResolvedValue({ items: [], hasMore: false });
  const getDoctor = jest.fn().mockResolvedValue({ id: 'doctor-profile-id' });
  const reschedule = jest.fn().mockResolvedValue({ id: 'appointment-a', status: 'RESCHEDULED' });
  const cancel = jest.fn().mockResolvedValue({ appointment: { id: 'appointment-a', status: 'CANCELLED' } });

  beforeAll(async () => {
    const doctorControllers = (Reflect.getMetadata(MODULE_METADATA.CONTROLLERS, DoctorModule) as Array<typeof DoctorPetController | typeof DoctorController>)
      .filter((controller) => controller === DoctorPetController || controller === DoctorController);
    expect(doctorControllers).toEqual([DoctorPetController, DoctorController]);
    expect(Reflect.getMetadata(MODULE_METADATA.CONTROLLERS, PetModule)).not.toContain(DoctorPetController);

    const module = await Test.createTestingModule({
      controllers: [...doctorControllers, AppointmentController],
      providers: [
        { provide: PetService, useValue: { getPetsForVeterinarian: getPets, getVeterinaryPetOwners: getOwners } },
        { provide: DoctorService, useValue: { getDoctorById: getDoctor } },
        { provide: AppointmentService, useValue: { rescheduleAppointment: reschedule, cancelAppointment: cancel } },
      ],
    }).overrideGuard(AuthGuard('jwt')).useValue({
      canActivate: (context: ExecutionContext) => {
        const request = context.switchToHttp().getRequest();
        request.user = { userId: 'fixture-user', roles: [request.headers['x-fixture-role'] ?? 'VETERINARIAN'] };
        return true;
      },
    }).compile();

    app = module.createNestApplication();
    app.setGlobalPrefix('api');
    app.enableVersioning({ type: VersioningType.URI, defaultVersion: '1' });
    app.useGlobalPipes(new ValidationPipe({ whitelist: true, transform: true }));
    await app.listen(0, '127.0.0.1');
    base = (await app.getUrl()) + '/api/v1';
  });

  afterAll(async () => { await app?.close(); });

  it('routes both pet directories to the guarded veterinary handler and preserves generic profile lookup', async () => {
    for (const path of ['/doctors/pets', '/doctors/pets/directory']) {
      expect((await fetch(base + path)).status).toBe(200);
    }
    expect(getPets).toHaveBeenCalledTimes(2);
    expect(getDoctor).not.toHaveBeenCalled();
    expect((await fetch(base + '/doctors/pets', { headers: { 'x-fixture-role': 'PATIENT' } })).status).toBe(403);
    const response = await fetch(base + '/doctors/doctor-profile-id');
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ id: 'doctor-profile-id' });
    expect(getDoctor).toHaveBeenCalledWith('doctor-profile-id', expect.objectContaining({ userId: 'fixture-user' }));
  });

  it('routes the guardian directory through validation and veterinary role checks', async () => {
    const path = base + '/doctors/pets/owners';
    expect((await fetch(path + '?page=2&limit=5')).status).toBe(200);
    expect(getOwners).toHaveBeenCalledWith('fixture-user', expect.objectContaining({ page: 2, limit: 5 }));
    expect((await fetch(path + '?limit=101')).status).toBe(400);
    expect((await fetch(path, { headers: { 'x-fixture-role': 'PATIENT' } })).status).toBe(403);
    expect(getOwners).toHaveBeenCalledTimes(1);
  });

  it.each(['PUT', 'PATCH'])('keeps %s reschedule and cancellation on the same guarded, validated services', async (method) => {
    const options = (body: object, role = 'VETERINARIAN') => ({
      method, headers: { 'Content-Type': 'application/json', 'x-fixture-role': role }, body: JSON.stringify(body),
    });
    const date = { appointmentDate: '2030-01-02', startTime: '09:30' };
    const reason = { cancellationReason: 'Fictional reason' };
    expect((await fetch(base + '/appointments/appointment-a/reschedule', options(date))).status).toBe(200);
    expect((await fetch(base + '/appointments/appointment-a/cancel', options(reason))).status).toBe(200);
    expect(reschedule).toHaveBeenLastCalledWith('fixture-user', ['VETERINARIAN'], 'appointment-a', expect.objectContaining(date));
    expect(cancel).toHaveBeenLastCalledWith('fixture-user', ['VETERINARIAN'], 'appointment-a', expect.objectContaining(reason));
    expect((await fetch(base + '/appointments/appointment-a/reschedule', options({ startTime: 'invalid' }))).status).toBe(400);
    expect((await fetch(base + '/appointments/appointment-a/cancel', options(reason, 'RECEPTIONIST'))).status).toBe(403);
  });
});

