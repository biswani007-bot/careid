import React from 'react';
import { useNavigate } from 'react-router-dom';
import { Calendar, FileText, PawPrint } from 'lucide-react';

interface VeterinaryModuleEmptyPageProps {
  mode: 'appointments' | 'prescriptions';
}

export const VeterinaryModuleEmptyPage: React.FC<VeterinaryModuleEmptyPageProps> = ({
  mode,
}) => {
  const navigate = useNavigate();
  const isAppointments = mode === 'appointments';

  return (
    <div className="space-y-6 pb-10 font-sans">
      <section className="flex flex-col md:flex-row md:items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl sm:text-[32px] font-bold text-[#191c1d] leading-10 tracking-[-0.8px]">
            {isAppointments ? 'Pet Appointments' : 'Veterinary Prescriptions'}
          </h1>
          <p className="text-sm text-[#494552] mt-1 font-medium">
            {isAppointments
              ? 'Scheduled companion animal visits and clinic availability'
              : 'Veterinary medication orders and companion animal dispense records'}
          </p>
        </div>

        <button
          type="button"
          onClick={() => navigate('/veterinary/pets')}
          className="h-[38px] px-4 rounded-lg bg-white border border-[#5b14b8] text-sm font-semibold text-[#5b14b8] hover:bg-purple-50 transition-colors flex items-center gap-2 shadow-sm cursor-pointer self-start md:self-auto"
        >
          <PawPrint className="size-4" aria-hidden="true" />
          <span>Open Pet Patients</span>
        </button>
      </section>

      <div className="bg-white rounded-2xl border border-[#e1e3e4] shadow-sm p-12 flex flex-col items-center justify-center text-center min-h-[380px]">
        <div className="size-12 rounded-full bg-slate-100 text-[#7a7583] flex items-center justify-center mb-3">
          {isAppointments ? (
            <Calendar className="size-6" aria-hidden="true" />
          ) : (
            <FileText className="size-6" aria-hidden="true" />
          )}
        </div>
        <h2 className="text-base font-bold text-[#191c1d]">
          {isAppointments
            ? 'No Pet Appointments Scheduled'
            : 'No Veterinary Prescriptions Recorded'}
        </h2>
        <p className="text-xs text-[#7a7583] mt-1.5 max-w-[380px] leading-relaxed">
          {isAppointments
            ? 'Your pet appointment schedule is currently clear. Companion animal bookings will appear here when scheduled.'
            : 'No veterinary prescriptions are on file yet. Document companion animal treatments from Pet Medical Records.'}
        </p>
        <button
          type="button"
          onClick={() => navigate('/veterinary/pets')}
          className="mt-4 px-4 py-2 rounded-lg bg-[#28006d] text-xs font-semibold text-white hover:bg-[#3f1d8b] transition-colors flex items-center gap-1.5 cursor-pointer"
        >
          <PawPrint className="size-3.5" aria-hidden="true" />
          <span>View Pet Patients</span>
        </button>
      </div>
    </div>
  );
};
