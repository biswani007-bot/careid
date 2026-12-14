import React, { useState, useEffect, useMemo, useCallback } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import {
  Activity,
  AlertTriangle,
  Calendar,
  CheckCircle2,
  MapPin,
  PawPrint,
  RotateCw,
  Syringe,
  TriangleAlert,
  Users,
} from 'lucide-react';
import {
  doctorPetService,
  PetRecord,
  PetVaccination,
  PetClinicalRecord,
  VeterinaryAppointment,
} from '@/services/doctorPetService';
import { useAuth } from '@/context/AuthContext';
import { formatLocalCalendarDate } from '@/utils/appointmentDateUtils';
import { getVeterinaryVaccinationDueStatus, type VeterinaryVaccinationDueStatus } from '@/utils/veterinaryVaccinationDates';

interface FlattenedVaccineReminder {
  vaccine: PetVaccination;
  pet: PetRecord;
  status: VeterinaryVaccinationDueStatus;
}

const VACCINATION_STATUS: Record<VeterinaryVaccinationDueStatus, { label: string; color: string }> = {
  overdue: { label: 'OVERDUE', color: 'bg-rose-50 text-rose-700' },
  'due-today': { label: 'DUE TODAY', color: 'bg-amber-50 text-amber-700' },
  'due-soon': { label: 'DUE SOON', color: 'bg-amber-50 text-amber-700' },
  current: { label: 'CURRENT', color: 'bg-emerald-50 text-emerald-700' },
  unscheduled: { label: 'DUE DATE UNAVAILABLE', color: 'bg-slate-100 text-slate-700' },
};

interface FlattenedEncounter {
  encounter: PetClinicalRecord;
  pet: PetRecord;
}

export const VeterinaryDashboardPage: React.FC = () => {
  const navigate = useNavigate();
  const { user } = useAuth();

  const [pets, setPets] = useState<PetRecord[]>([]);
  const [totalPets, setTotalPets] = useState<number | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const [schedule, setSchedule] = useState<{
    items: VeterinaryAppointment[];
    total: number;
    remaining: number;
  } | null>(null);
  const [scheduleError, setScheduleError] = useState(false);

  const fetchDashboardData = useCallback(async () => {
    setLoading(true);
    setError(null);
    setScheduleError(false);
    const [petsResult, scheduleResult] = await Promise.allSettled([
      doctorPetService.getAllPets({ limit: 100 }),
      doctorPetService.getAssignedAppointments({ date: formatLocalCalendarDate(), limit: 10 }),
    ]);
    if (petsResult.status === 'fulfilled') {
      setPets(petsResult.value.data);
      setTotalPets(petsResult.value.total);
    } else {
      setPets([]);
      setTotalPets(null);
      setError('Failed to retrieve pet patient data');
    }
    setSchedule(scheduleResult.status === 'fulfilled' ? scheduleResult.value : null);
    setScheduleError(scheduleResult.status === 'rejected');
    setLoading(false);
  }, []);

  useEffect(() => {
    fetchDashboardData();
  }, [fetchDashboardData]);

  const currentDateFormatted = useMemo(() => {
    return new Date().toLocaleDateString('en-US', {
      weekday: 'long',
      month: 'short',
      day: 'numeric',
    });
  }, []);

  const greetingTimeOfDay = useMemo(() => {
    const hours = new Date().getHours();
    if (hours < 12) return 'Good Morning';
    if (hours < 17) return 'Good Afternoon';
    return 'Good Evening';
  }, []);

  const doctorDisplayName = useMemo(() => {
    if (user?.fullName) {
      return user.fullName.startsWith('Dr.') ? user.fullName : `Dr. ${user.fullName}`;
    }
    return 'Veterinarian';
  }, [user?.fullName]);

  const departmentName = useMemo(() => {
    if (user?.specialty) {
      return `${user.specialty} Department`;
    }
    return 'Veterinary Medicine';
  }, [user?.specialty]);

  // Compute metrics from real veterinary data
  const partialCohort = totalPets !== null && pets.length < totalPets;
  const cohortLabel = partialCohort ? `First ${pets.length} of ${totalPets} animals` : null;
  const today = formatLocalCalendarDate();

  const allReminders: FlattenedVaccineReminder[] = [];
  const allEncounters: FlattenedEncounter[] = [];

  pets.forEach((pet) => {
    (pet.vaccinations || []).forEach((vac) => {
      allReminders.push({
        vaccine: vac,
        pet,
        status: getVeterinaryVaccinationDueStatus(vac.dueDate, today),
      });
    });

    (pet.clinicalRecords || []).forEach((enc) => {
      allEncounters.push({ encounter: enc, pet });
    });
  });

  allReminders.sort((a, b) => {
    const order = Number(a.status === 'unscheduled') - Number(b.status === 'unscheduled');
    return order || (a.vaccine.dueDate ?? '').localeCompare(b.vaccine.dueDate ?? '');
  });

  allEncounters.sort(
    (a, b) =>
      new Date(b.encounter.createdAt).getTime() - new Date(a.encounter.createdAt).getTime()
  );

  const dueOrOverdueCount = allReminders.filter((r) => ['overdue', 'due-today', 'due-soon'].includes(r.status)).length;
  const totalEncounters = allEncounters.length;

  const isAccountActive = !user?.status || user.status.toUpperCase() === 'ACTIVE';
  const licenseStatusLabel = user?.profile?.licenseStatus || 'Pending Verification';
  const isLicenseVerified = licenseStatusLabel.toLowerCase().includes('verified');
  const isRestricted = !isAccountActive || !isLicenseVerified;

  return (
    <div className="space-y-6 pb-10 font-sans">
      {/* Account / License Restriction Banner */}
      {isRestricted && (
        <div className="p-4 rounded-xl bg-amber-50 border border-amber-200 text-amber-900 flex items-start gap-3">
          <AlertTriangle className="size-5 text-amber-600 shrink-0 mt-0.5" />
          <div className="text-xs space-y-1">
            <p className="font-semibold text-sm text-amber-950">
              {!isAccountActive
                ? 'Veterinary Account Inactive'
                : 'Veterinary License Verification Pending'}
            </p>
            <p>
              {!isAccountActive
                ? 'Your account is currently deactivated. Contact a CareID administrator to reactivate clinical access.'
                : 'Pet patient directory and clinical documentation remain restricted until your veterinary license is verified by an administrator.'}
            </p>
          </div>
        </div>
      )}

      {/* Error Alert if any */}
      {error && !isRestricted && (
        <div className="p-4 rounded-xl bg-red-50 border border-red-200 text-[#ba1a1a] flex items-center gap-3">
          <AlertTriangle className="size-5 shrink-0" />
          <span className="text-xs font-medium">{error}</span>
        </div>
      )}

      {/* 1. Greeting & Action Header (Matches Human Doctor DashboardPage.tsx) */}
      <section
        aria-label="Veterinarian Greeting"
        className="flex flex-wrap items-start justify-between gap-4"
      >
        <div>
          <h1 className="text-2xl sm:text-[32px] font-bold text-[#191c1d] leading-10 tracking-[-0.8px]">
            {greetingTimeOfDay}, {doctorDisplayName}
          </h1>

          <div className="flex items-center gap-2 text-sm text-[#494552] mt-1 font-medium flex-wrap">
            <span className="flex items-center gap-1.5">
              <Calendar className="size-4 text-[#494552]" aria-hidden="true" />
              <span>{currentDateFormatted}</span>
            </span>
            <span aria-hidden="true" className="text-[#cbc4d4]">&bull;</span>
            <span className="flex items-center gap-1.5">
              <MapPin className="size-4 text-[#494552]" aria-hidden="true" />
              <span>{departmentName}</span>
            </span>
          </div>
        </div>

        <div className="flex min-w-0 flex-wrap items-center gap-2 sm:gap-3">
          <button
            type="button"
            onClick={() => fetchDashboardData()}
            disabled={loading}
            title="Synchronize Veterinary Data"
            className="h-[38px] px-3.5 rounded-lg bg-white border border-[#cbc4d4] text-sm font-semibold text-[#494552] hover:bg-slate-50 transition-colors flex items-center gap-2 shadow-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8] cursor-pointer disabled:opacity-60"
          >
            <RotateCw
              className={`size-3.5 text-[#494552] ${loading ? 'animate-spin text-[#5b14b8]' : ''}`}
              aria-hidden="true"
            />
            <span className="text-xs">{loading ? 'Syncing...' : 'Sync'}</span>
          </button>

          <button
            type="button"
            disabled={isRestricted}
            onClick={() => navigate('/veterinary/pets')}
            className="h-[38px] px-4 rounded-lg bg-white border border-[#cbc4d4] text-sm font-semibold text-[#191c1d] hover:bg-slate-50 disabled:opacity-50 transition-colors flex items-center gap-2 shadow-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8] cursor-pointer"
          >
            <PawPrint className="size-4 text-[#494552]" aria-hidden="true" />
            <span>Pet Patients</span>
          </button>

          <button
            type="button"
            onClick={() => navigate('/veterinary/appointments')}
            className="h-[38px] px-4 rounded-lg bg-white border border-[#5b14b8] text-sm font-semibold text-[#5b14b8] hover:bg-purple-50 transition-colors flex items-center gap-2 shadow-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8] cursor-pointer"
          >
            <Calendar className="size-4 text-[#5b14b8]" aria-hidden="true" />
            <span>Pet Appointments</span>
          </button>
        </div>
      </section>

      {/* 2. Key Performance Metrics - Bento Grid Style (Matches Human Doctor DashboardPage.tsx) */}
      <section
        aria-label="Key Performance Metrics"
        className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,13rem),1fr))] gap-4"
      >
        {/* Metric 1: Pet Appointments */}
        <Link
          to="/veterinary/appointments"
          className="relative bg-white rounded-2xl border border-[#e1e3e4] p-5 shadow-sm overflow-hidden flex flex-col justify-between min-h-[140px] min-w-0 gap-4 hover:border-[#5b14b8]/40 transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-[#5b14b8]"
        >
          <div
            className="absolute -top-3 -right-3 size-24 rounded-full bg-[#5b14b8]/10 blur-xl pointer-events-none"
            aria-hidden="true"
          />
          <div className="flex items-start justify-between">
            <h2 className="text-sm font-medium text-[#494552] leading-snug max-w-[130px]">
              Today&apos;s Pet Appointments
            </h2>
            <div className="size-8 rounded-full bg-[#28006d]/10 flex items-center justify-center shrink-0">
              <Users className="size-4 text-[#28006d]" aria-hidden="true" />
            </div>
          </div>
          <div className="flex flex-wrap items-end justify-between gap-2">
            <span className="text-3xl sm:text-[40px] font-bold text-[#191c1d] leading-none tracking-[-0.8px]">
              {schedule?.total ?? '—'}
            </span>
            <span className="bg-[#76f1ff]/40 text-[#006971] text-xs font-semibold px-2.5 py-1 rounded">
              {schedule ? `${schedule.remaining} remaining` : 'Schedule unavailable'}
            </span>
          </div>
        </Link>

        {/* Metric 2: Pet Patients */}
        <Link
          to="/veterinary/pets"
          className="relative bg-white rounded-2xl border border-[#e1e3e4] p-5 shadow-sm overflow-hidden flex flex-col justify-between min-h-[140px] min-w-0 gap-4 hover:border-[#006971]/40 transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-[#5b14b8]"
        >
          <div
            className="absolute -top-3 -right-3 size-24 rounded-full bg-[#006971]/10 blur-xl pointer-events-none"
            aria-hidden="true"
          />
          <div className="flex items-start justify-between">
            <h2 className="text-sm font-medium text-[#494552] leading-snug max-w-[120px]">
              Pet Patients
            </h2>
            <div className="size-8 rounded-full bg-[#006971]/10 flex items-center justify-center shrink-0">
              <PawPrint className="size-4 text-[#006971]" aria-hidden="true" />
            </div>
          </div>
          <div className="flex flex-wrap items-end justify-between gap-2">
            {loading ? (
              <div className="h-9 w-16 bg-slate-200/80 rounded animate-pulse" />
            ) : (
              <>
                <span className="text-3xl sm:text-[40px] font-bold text-[#191c1d] leading-none tracking-[-0.8px]">
                  {totalPets ?? '—'}
                </span>
                <span className="text-xs font-medium text-[#494552] pb-0.5">
                  {totalPets === null ? 'Unavailable' : 'Active cohort'}
                </span>
              </>
            )}
          </div>
        </Link>

        {/* Metric 3: Immunizations Due */}
        <Link
          to="/veterinary/pets?tab=vaccinations"
          className="relative bg-white rounded-2xl border border-[#e1e3e4] p-5 shadow-sm overflow-hidden flex flex-col justify-between min-h-[140px] min-w-0 gap-4 hover:border-[#ba1a1a]/40 transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-[#5b14b8]"
        >
          <div
            className="absolute -top-3 -right-3 size-24 rounded-full bg-[#ba1a1a]/10 blur-xl pointer-events-none"
            aria-hidden="true"
          />
          <div className="flex items-start justify-between">
            <h2 className="text-sm font-medium text-[#ba1a1a] leading-snug">
              Immunizations Due
            </h2>
            <div className="size-8 rounded-full bg-[#ba1a1a]/10 flex items-center justify-center shrink-0">
              <TriangleAlert className="size-4 text-[#ba1a1a]" aria-hidden="true" />
            </div>
          </div>
          <div className="flex flex-wrap items-end justify-between gap-2">
            {loading ? (
              <div className="h-9 w-16 bg-slate-200/80 rounded animate-pulse" />
            ) : (
              <>
                <span className="text-3xl sm:text-[40px] font-bold text-[#ba1a1a] leading-none tracking-[-0.8px]">
                  {totalPets === null ? '—' : dueOrOverdueCount}
                </span>
                <span
                  className={`text-xs font-semibold px-2.5 py-1 rounded ${
                    dueOrOverdueCount > 0
                      ? 'bg-[#ba1a1a] text-white'
                      : 'bg-slate-100 text-[#494552]'
                  }`}
                >
                  {totalPets === null ? 'Unavailable' : dueOrOverdueCount > 0 ? 'Requires Action' : 'None due in this view'}
                </span>
                {cohortLabel && <span className="basis-full text-xs text-[#494552]">{cohortLabel}</span>}
              </>
            )}
          </div>
        </Link>

        {/* Metric 4: Veterinary Encounters */}
        <Link
          to="/veterinary/pets?tab=encounters"
          className="relative bg-white rounded-2xl border border-[#e1e3e4] p-5 shadow-sm overflow-hidden flex flex-col justify-between min-h-[140px] min-w-0 gap-4 hover:border-slate-300 transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-[#5b14b8]"
        >
          <div
            className="absolute -top-3 -right-3 size-24 rounded-full bg-slate-200/50 blur-xl pointer-events-none"
            aria-hidden="true"
          />
          <div className="flex items-start justify-between">
            <h2 className="text-sm font-medium text-[#494552] leading-snug">
              Pet Encounters
            </h2>
            <div className="size-8 rounded-full bg-[#f3f4f5] flex items-center justify-center shrink-0">
              <Activity className="size-4 text-[#494552]" aria-hidden="true" />
            </div>
          </div>
          <div className="flex flex-wrap items-end justify-between gap-2">
            {loading ? (
              <div className="h-9 w-16 bg-slate-200/80 rounded animate-pulse" />
            ) : (
              <>
                <span className="text-3xl sm:text-[40px] font-bold text-[#191c1d] leading-none tracking-[-0.8px]">
                  {totalPets === null ? '—' : totalEncounters}
                </span>
                <span className="text-xs font-medium text-[#7a7583] pb-0.5">
                  {totalPets === null ? 'Unavailable' : cohortLabel ?? 'Encounter records'}
                </span>
              </>
            )}
          </div>
        </Link>
      </section>

      {/* 3. Main Content Grid (Matches Human Doctor DashboardPage.tsx) */}
      <section
        aria-label="Veterinary Operations"
        className="grid grid-cols-1 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)] gap-4"
      >
        {/* Left: Today's Pet Schedule */}
        <div className="min-w-0 bg-white rounded-2xl border border-[#e1e3e4] shadow-sm flex flex-col min-h-[20rem] lg:min-h-[28rem]">
          <div className="px-5 py-4 border-b border-[#e1e3e4] flex flex-wrap items-center justify-between gap-2">
            <h3 className="text-lg font-bold text-[#191c1d]">
              Today&apos;s Pet Schedule
            </h3>
            <button
              type="button"
              onClick={() => navigate('/veterinary/appointments')}
              className="text-xs font-semibold text-[#5b14b8] hover:underline cursor-pointer focus:outline-none focus:ring-1 focus:ring-[#5b14b8] rounded"
            >
              View Pet Appointments
            </button>
          </div>

          {schedule?.items.length ? (
            <ul className="divide-y divide-[#e1e3e4] px-5">
              {schedule.items.map((appointment) => (
                <li key={appointment.id} className="flex flex-wrap justify-between gap-x-3 gap-y-1 py-3 text-sm">
                  <span className="font-semibold [overflow-wrap:anywhere]">{appointment.petName}</span>
                  <span>{appointment.startTime} Â· {appointment.status.toLowerCase().replace(/_/g, ' ')}</span>
                </li>
              ))}
            </ul>
          ) : (
            <div className="p-4 sm:p-8 flex-1 flex flex-col items-center justify-center text-center">
              <div className="size-12 rounded-full bg-slate-100 text-[#7a7583] flex items-center justify-center mb-3">
                <Calendar className="size-6" aria-hidden="true" />
              </div>
              <h4 className="text-base font-bold text-[#191c1d]">
                {loading ? 'Loading pet appointments…' : scheduleError ? 'Pet schedule unavailable' : 'No Pet Appointments Scheduled Today'}
              </h4>
              <p className="text-xs text-[#7a7583] mt-1.5 max-w-[360px] leading-relaxed">
                {scheduleError ? 'Use Sync to try again.' : !loading && 'Booked companion animal visits will appear here.'}
              </p>
              <button
                type="button"
                disabled={isRestricted}
                onClick={() => navigate('/veterinary/pets')}
                className="mt-4 px-4 py-2 rounded-lg bg-[#28006d] text-xs font-semibold text-white hover:bg-[#3f1d8b] disabled:opacity-50 transition-colors flex items-center gap-1.5 focus:outline-none focus:ring-1 focus:ring-[#28006d] cursor-pointer"
              >
                <PawPrint className="size-3.5" aria-hidden="true" />
                <span>Open Pet Patients</span>
              </button>
            </div>
          )}
        </div>

        {/* Right: Recent Pet Patients & Immunizations */}
        <div className="bg-white rounded-2xl border border-[#e1e3e4] shadow-sm flex flex-col min-h-[20rem] lg:min-h-[28rem]">
          <div className="px-5 py-4 border-b border-[#e1e3e4] flex flex-wrap items-center justify-between gap-2">
            <h3 className="text-lg font-bold text-[#191c1d]">
              Pet Medical Records
            </h3>
            <button
              type="button"
              onClick={() => navigate('/veterinary/pets?tab=vault')}
              className="text-xs font-semibold text-[#5b14b8] hover:underline cursor-pointer focus:outline-none focus:ring-1 focus:ring-[#5b14b8] rounded"
            >
              View All
            </button>
          </div>

          <div className="p-4 sm:p-5 flex-1 lg:max-h-96 overflow-y-auto">
            {loading ? (
              <div className="space-y-3">
                <div className="h-14 bg-slate-100 rounded-xl animate-pulse" />
                <div className="h-14 bg-slate-100 rounded-xl animate-pulse" />
                <div className="h-14 bg-slate-100 rounded-xl animate-pulse" />
              </div>
            ) : error ? (
              <p role="status" className="text-sm text-slate-600">Pet records unavailable. Use Sync to try again.</p>
            ) : allReminders.length > 0 ? (
              <div className="divide-y divide-slate-100">
                {allReminders.slice(0, 6).map((item, idx) => (
                  <div key={item.vaccine.id || idx} className="py-3 flex items-center justify-between gap-3">
                    <div className="min-w-0 flex-1">
                      <p className="text-sm font-bold text-[#191c1d] truncate">
                        {item.pet.name}{' '}
                        <span className="text-xs font-normal text-[#7a7583]">
                          ({item.pet.species})
                        </span>
                      </p>
                      <p className="text-xs text-[#494552] truncate mt-0.5 flex items-center gap-1">
                        <Syringe className="size-3 text-[#5b14b8] shrink-0" />
                        <span>{item.vaccine.vaccineName}</span>
                      </p>
                    </div>
                    <span
                      className={`px-2 py-0.5 rounded-full text-[10px] font-semibold max-w-[45%] text-center ${VACCINATION_STATUS[item.status].color}`}
                    >
                      {VACCINATION_STATUS[item.status].label}
                    </span>
                  </div>
                ))}
              </div>
            ) : (
              <div className="h-full flex flex-col items-center justify-center text-center px-4">
                <div className="size-12 rounded-full bg-slate-100 text-[#7a7583] flex items-center justify-center mb-3">
                  <CheckCircle2 className="size-6" aria-hidden="true" />
                </div>
                <h4 className="text-base font-bold text-[#191c1d]">
                  No Pet Records Yet
                </h4>
                <p className="text-xs text-[#7a7583] mt-1.5 leading-relaxed">
                  Pet immunization alerts and companion animal clinical summaries will appear here.
                </p>
              </div>
            )}
          </div>
        </div>
      </section>
    </div>
  );
};
