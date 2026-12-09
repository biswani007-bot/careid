import React, { useState, useEffect, useMemo, useCallback } from 'react';
import { useNavigate } from 'react-router-dom';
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
} from '@/services/doctorPetService';
import { useAuth } from '@/context/AuthContext';

interface FlattenedVaccineReminder {
  vaccine: PetVaccination;
  pet: PetRecord;
  isOverdue: boolean;
  isDueSoon: boolean;
}

interface FlattenedEncounter {
  encounter: PetClinicalRecord;
  pet: PetRecord;
}

export const VeterinaryDashboardPage: React.FC = () => {
  const navigate = useNavigate();
  const { user } = useAuth();

  const [pets, setPets] = useState<PetRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const fetchDashboardData = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await doctorPetService.getAllPets({ limit: 100 });
      setPets(res.data || []);
    } catch (err: any) {
      console.error('Failed to load veterinary dashboard data:', err);
      setError(err?.message || 'Failed to retrieve pet patient data');
    } finally {
      setLoading(false);
    }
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
  const totalPets = pets.length;
  const now = new Date();
  const thirtyDaysAhead = new Date();
  thirtyDaysAhead.setDate(now.getDate() + 30);

  const allReminders: FlattenedVaccineReminder[] = [];
  const allEncounters: FlattenedEncounter[] = [];

  pets.forEach((pet) => {
    (pet.vaccinations || []).forEach((vac) => {
      let isOverdue = false;
      let isDueSoon = false;
      if (vac.dueDate) {
        const due = new Date(vac.dueDate);
        if (due < now) {
          isOverdue = true;
        } else if (due <= thirtyDaysAhead) {
          isDueSoon = true;
        }
      }
      allReminders.push({ vaccine: vac, pet, isOverdue, isDueSoon });
    });

    (pet.clinicalRecords || []).forEach((enc) => {
      allEncounters.push({ encounter: enc, pet });
    });
  });

  allReminders.sort((a, b) => {
    if (a.isOverdue && !b.isOverdue) return -1;
    if (!a.isOverdue && b.isOverdue) return 1;
    const dateA = a.vaccine.dueDate ? new Date(a.vaccine.dueDate).getTime() : 0;
    const dateB = b.vaccine.dueDate ? new Date(b.vaccine.dueDate).getTime() : 0;
    return dateA - dateB;
  });

  allEncounters.sort(
    (a, b) =>
      new Date(b.encounter.createdAt).getTime() - new Date(a.encounter.createdAt).getTime()
  );

  const dueOrOverdueCount = allReminders.filter((r) => r.isOverdue || r.isDueSoon).length;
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
        className="flex flex-col md:flex-row md:items-center justify-between gap-4"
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
            <span aria-hidden="true" className="text-[#cbc4d4]">•</span>
            <span className="flex items-center gap-1.5">
              <MapPin className="size-4 text-[#494552]" aria-hidden="true" />
              <span>{departmentName}</span>
            </span>
          </div>
        </div>

        <div className="flex items-center gap-3 shrink-0 flex-wrap">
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
        className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4 mt-6"
      >
        {/* Metric 1: Pet Appointments */}
        <div
          onClick={() => navigate('/veterinary/appointments')}
          className="relative bg-white rounded-2xl border border-[#e1e3e4] p-5 shadow-sm overflow-hidden flex flex-col justify-between h-[140px] cursor-pointer hover:border-[#5b14b8]/40 transition-colors"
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
          <div className="flex items-end justify-between">
            <span className="text-3xl sm:text-[40px] font-bold text-[#191c1d] leading-none tracking-[-0.8px]">
              0
            </span>
            <span className="bg-[#76f1ff]/40 text-[#006971] text-xs font-semibold px-2.5 py-1 rounded">
              0 remaining
            </span>
          </div>
        </div>

        {/* Metric 2: Pet Patients */}
        <div
          onClick={() => navigate('/veterinary/pets')}
          className="relative bg-white rounded-2xl border border-[#e1e3e4] p-5 shadow-sm overflow-hidden flex flex-col justify-between h-[140px] cursor-pointer hover:border-[#006971]/40 transition-colors"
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
          <div className="flex items-end justify-between">
            {loading ? (
              <div className="h-9 w-16 bg-slate-200/80 rounded animate-pulse" />
            ) : (
              <>
                <span className="text-3xl sm:text-[40px] font-bold text-[#191c1d] leading-none tracking-[-0.8px]">
                  {totalPets}
                </span>
                <span className="text-xs font-medium text-[#494552] pb-0.5">
                  Active cohort
                </span>
              </>
            )}
          </div>
        </div>

        {/* Metric 3: Immunizations Due */}
        <div
          onClick={() => navigate('/veterinary/pets?tab=vaccinations')}
          className="relative bg-white rounded-2xl border border-[#e1e3e4] p-5 shadow-sm overflow-hidden flex flex-col justify-between h-[140px] cursor-pointer hover:border-[#ba1a1a]/40 transition-colors"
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
          <div className="flex items-end justify-between">
            {loading ? (
              <div className="h-9 w-16 bg-slate-200/80 rounded animate-pulse" />
            ) : (
              <>
                <span className="text-3xl sm:text-[40px] font-bold text-[#ba1a1a] leading-none tracking-[-0.8px]">
                  {dueOrOverdueCount}
                </span>
                <span
                  className={`text-xs font-semibold px-2.5 py-1 rounded ${
                    dueOrOverdueCount > 0
                      ? 'bg-[#ba1a1a] text-white'
                      : 'bg-slate-100 text-[#494552]'
                  }`}
                >
                  {dueOrOverdueCount > 0 ? 'Requires Action' : 'All Clear'}
                </span>
              </>
            )}
          </div>
        </div>

        {/* Metric 4: Veterinary Encounters */}
        <div
          onClick={() => navigate('/veterinary/pets?tab=encounters')}
          className="relative bg-white rounded-2xl border border-[#e1e3e4] p-5 shadow-sm overflow-hidden flex flex-col justify-between h-[140px] cursor-pointer hover:border-slate-300 transition-colors"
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
          <div className="flex items-end justify-between">
            {loading ? (
              <div className="h-9 w-16 bg-slate-200/80 rounded animate-pulse" />
            ) : (
              <>
                <span className="text-3xl sm:text-[40px] font-bold text-[#191c1d] leading-none tracking-[-0.8px]">
                  {totalEncounters}
                </span>
                <span className="text-xs font-medium text-[#7a7583] pb-0.5">
                  SOAP records
                </span>
              </>
            )}
          </div>
        </div>
      </section>

      {/* 3. Main Content Grid (Matches Human Doctor DashboardPage.tsx) */}
      <section
        aria-label="Veterinary Operations"
        className="grid grid-cols-1 lg:grid-cols-3 gap-4 mt-4 items-start"
      >
        {/* Left: Today's Pet Schedule */}
        <div className="lg:col-span-2 bg-white rounded-2xl border border-[#e1e3e4] shadow-sm flex flex-col h-[500px]">
          <div className="px-5 py-4 border-b border-[#e1e3e4] flex items-center justify-between">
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

          <div className="p-8 flex-1 flex flex-col items-center justify-center text-center">
            <div className="size-12 rounded-full bg-slate-100 text-[#7a7583] flex items-center justify-center mb-3">
              <Calendar className="size-6" aria-hidden="true" />
            </div>
            <h4 className="text-base font-bold text-[#191c1d]">
              No Pet Appointments Scheduled Today
            </h4>
            <p className="text-xs text-[#7a7583] mt-1.5 max-w-[360px] leading-relaxed">
              Your veterinary schedule is currently clear for today. Companion animal visits will appear here once booked.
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
        </div>

        {/* Right: Recent Pet Patients & Immunizations */}
        <div className="bg-white rounded-2xl border border-[#e1e3e4] shadow-sm flex flex-col h-[500px]">
          <div className="px-5 py-4 border-b border-[#e1e3e4] flex items-center justify-between">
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

          <div className="p-5 flex-1 overflow-y-auto">
            {loading ? (
              <div className="space-y-3">
                <div className="h-14 bg-slate-100 rounded-xl animate-pulse" />
                <div className="h-14 bg-slate-100 rounded-xl animate-pulse" />
                <div className="h-14 bg-slate-100 rounded-xl animate-pulse" />
              </div>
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
                      className={`px-2 py-0.5 rounded-full text-[10px] font-semibold shrink-0 ${
                        item.isOverdue
                          ? 'bg-rose-50 text-rose-700'
                          : item.isDueSoon
                          ? 'bg-amber-50 text-amber-700'
                          : 'bg-emerald-50 text-emerald-700'
                      }`}
                    >
                      {item.isOverdue ? 'OVERDUE' : item.isDueSoon ? 'DUE SOON' : 'CURRENT'}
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
