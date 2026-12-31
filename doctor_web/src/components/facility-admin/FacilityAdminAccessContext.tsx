import React, { createContext, useContext } from 'react';
import { useNavigate } from 'react-router-dom';
import { Loader2, ShieldOff } from 'lucide-react';
import {
  hasFacilityModuleAccess,
  type FacilityAdminMe,
  type FacilityModuleKey,
} from '@/services/facilityAdminService';

interface FacilityAdminAccessContextValue {
  me: FacilityAdminMe | undefined;
  isLoading: boolean;
  isMainFacilityAdmin: boolean;
  hasAccess: (required: FacilityModuleKey | FacilityModuleKey[]) => boolean;
  refreshMe: () => Promise<void>;
}

const FacilityAdminAccessContext = createContext<FacilityAdminAccessContextValue>({
  me: undefined,
  isLoading: true,
  isMainFacilityAdmin: false,
  hasAccess: () => false,
  refreshMe: async () => undefined,
});

export const FacilityAdminAccessProvider: React.FC<{
  me: FacilityAdminMe | undefined;
  isLoading: boolean;
  refreshMe: () => Promise<void>;
  children: React.ReactNode;
}> = ({ me, isLoading, refreshMe, children }) => {
  const isMainFacilityAdmin = me?.user?.facilityRole === 'MAIN_FACILITY_ADMIN';
  const hasAccess = (required: FacilityModuleKey | FacilityModuleKey[]) =>
    hasFacilityModuleAccess(me, required);

  return (
    <FacilityAdminAccessContext.Provider
      value={{ me, isLoading, isMainFacilityAdmin, hasAccess, refreshMe }}
    >
      {children}
    </FacilityAdminAccessContext.Provider>
  );
};

export function useFacilityAdminAccess() {
  return useContext(FacilityAdminAccessContext);
}

export const FacilityAdminPermissionGuard: React.FC<{
  module?: FacilityModuleKey | FacilityModuleKey[];
  mainAdminOnly?: boolean;
  children: React.ReactNode;
}> = ({ module, mainAdminOnly = false, children }) => {
  const navigate = useNavigate();
  const { me, isLoading, isMainFacilityAdmin, hasAccess } = useFacilityAdminAccess();

  if (isLoading && !me) {
    return (
      <div className="p-10 flex items-center justify-center gap-2 text-sm text-[#7a7583]">
        <Loader2 size={18} className="animate-spin text-[#5b14b8]" />
        Loading permissions...
      </div>
    );
  }

  const allowed = mainAdminOnly
    ? isMainFacilityAdmin
    : module
    ? hasAccess(module)
    : true;

  if (!allowed) {
    return (
      <div className="max-w-lg mx-auto my-12 bg-white rounded-2xl border border-[#e8e4ef] shadow-sm p-8 text-center space-y-4">
        <div className="w-12 h-12 mx-auto rounded-full bg-red-50 border border-red-200 text-red-600 flex items-center justify-center">
          <ShieldOff size={22} />
        </div>
        <h2 className="text-xl font-bold text-[#191c1d]">Access Denied</h2>
        <p className="text-sm text-[#60596c]">
          {mainAdminOnly
            ? 'Only Main Facility Admin accounts can access Role-Based Access management.'
            : 'You do not have permission to access this module. Contact your Main Facility Admin to request access.'}
        </p>
        <div className="pt-2">
          <button
            type="button"
            onClick={() => navigate('/facility-admin/profile')}
            className="px-5 py-2.5 rounded-xl bg-[#5b14b8] text-white text-sm font-semibold hover:bg-[#491096] transition-colors"
          >
            Go to My Profile
          </button>
        </div>
      </div>
    );
  }

  return <>{children}</>;
};
