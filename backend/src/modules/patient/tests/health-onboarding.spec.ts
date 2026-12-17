import 'reflect-metadata';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { UpdateMedicalSummaryDto } from '../presentation/dto/update-medical-summary.dto';

describe('UpdateMedicalSummaryDto — onboarding health fields validation', () => {
  it('preserves typed currentMedications and previousSurgeries items', async () => {
    const payload = {
      heightCm: 172.5,
      weightKg: 68.2,
      knownAllergies: ['SynthPollen (Sneezing)'],
      chronicConditions: ['Asthma'],
      currentMedications: [
        {
          name: 'SynthMed 10mg',
          strength: '10mg',
          dosage: '1 tab',
          frequency: 'daily',
          timing: 'Morning',
          schedule: '1 tab • daily • Morning',
        },
      ],
      previousSurgeries: [{ name: 'SynthProcedure', month: 'March', year: '2020' }],
      familyHealthHistory: ['Heart Disease'],
    };

    const instance = plainToInstance(UpdateMedicalSummaryDto, payload);
    const errors = await validate(instance, {
      whitelist: true,
      forbidNonWhitelisted: true,
    });
    expect(errors).toHaveLength(0);
    expect(instance.currentMedications).toHaveLength(1);
    expect(instance.currentMedications![0].name).toBe('SynthMed 10mg');
    expect(instance.previousSurgeries).toHaveLength(1);
    expect(instance.previousSurgeries![0].name).toBe('SynthProcedure');
    expect(instance.previousSurgeries![0].month).toBe('March');
    expect(instance.previousSurgeries![0].year).toBe('2020');
  });

  it('rejects out-of-range height and weight', async () => {
    const instance = plainToInstance(UpdateMedicalSummaryDto, {
      heightCm: 10,
      weightKg: 999,
    });
    const errors = await validate(instance);
    expect(errors.length).toBeGreaterThanOrEqual(2);
  });
});
