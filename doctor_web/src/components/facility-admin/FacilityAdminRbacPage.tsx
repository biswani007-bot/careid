import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  AlertCircle,
  CheckCircle2,
  Loader2,
  Plus,
  Save,
  Search,
  ShieldCheck,
  Trash2,
  UserPlus,
  Users,
  X,
} from 'lucide-react';
import {
  facilityAdminApi,
  FACILITY_MODULES_META,
  type FacilityCustomRoleItem,
  type FacilityModuleKey,
  type RbacRolesResponse,
} from '@/services/facilityAdminService';
import { FacilityAdminAddRoleModal } from './FacilityAdminAddRoleModal';
import { FacilityRoleMembersModal } from './FacilityRoleMembersModal';
import { useFacilityAdminAccess } from './FacilityAdminAccessContext';

export const FacilityAdminRbacPage: React.FC = () => {
  const { me, isMainFacilityAdmin } = useFacilityAdminAccess();
  const [data, setData] = useState<RbacRolesResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [successMsg, setSuccessMsg] = useState('');
  const [searchQuery, setSearchQuery] = useState('');

  // Create custom role modal
  const [isCreateRoleOpen, setIsCreateRoleOpen] = useState(false);
  const [newRoleName, setNewRoleName] = useState('');
  const [newRoleDesc, setNewRoleDesc] = useState('');
  const [creatingRole, setCreatingRole] = useState(false);
  const [createErr, setCreateErr] = useState('');

  // Existing Add Role (assign member to role) modal
  const [isAddMemberOpen, setIsAddMemberOpen] = useState(false);

  // Manage permissions modal
  const [editingRole, setEditingRole] = useState<FacilityCustomRoleItem | null>(null);
  const [selectedPerms, setSelectedPerms] = useState<Set<FacilityModuleKey>>(new Set());
  const [savingPerms, setSavingPerms] = useState(false);
  const [permErr, setPermErr] = useState('');

  // Safe delete state
  const [deleteTarget, setDeleteTarget] = useState<FacilityCustomRoleItem | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [deleteErr, setDeleteErr] = useState('');

  // Role members popup state
  const [viewingMembersRole, setViewingMembersRole] = useState<FacilityCustomRoleItem | null>(null);

  const loadRoles = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const res = await facilityAdminApi.getRbacRoles();
      setData(res);
    } catch (err) {
      setError(
        err instanceof Error ? err.message : 'Unable to load facility roles.',
      );
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadRoles();
  }, [loadRoles]);

  const modules = data?.availableModules?.length
    ? data.availableModules
    : FACILITY_MODULES_META;

  const filteredRoles = useMemo(() => {
    const rows = data?.roles || [];
    const q = searchQuery.trim().toLowerCase();
    if (!q) return rows;
    return rows.filter(
      (r) =>
        r.name.toLowerCase().includes(q) ||
        (r.description || '').toLowerCase().includes(q),
    );
  }, [data?.roles, searchQuery]);

  const openManagePermissions = (role: FacilityCustomRoleItem) => {
    if (role.isProtected) return;
    setPermErr('');
    setSuccessMsg('');
    setEditingRole(role);
    setSelectedPerms(new Set(role.permissions || []));
  };

  const toggleModule = (key: FacilityModuleKey) => {
    setSelectedPerms((prev) => {
      const next = new Set(prev);
      if (next.has(key)) next.delete(key);
      else next.add(key);
      return next;
    });
  };

  const handleSavePermissions = async () => {
    if (!editingRole) return;
    setSavingPerms(true);
    setPermErr('');
    try {
      const ordered = FACILITY_MODULES_META
        .map((m) => m.key)
        .filter((k) => selectedPerms.has(k));
      await facilityAdminApi.updateRbacRolePermissions(editingRole.id, ordered);
      setEditingRole(null);
      setSuccessMsg(`Saved permissions for "${editingRole.name}".`);
      await loadRoles();
    } catch (err) {
      setPermErr(
        err instanceof Error ? err.message : 'Failed to save permissions.',
      );
    } finally {
      setSavingPerms(false);
    }
  };

  const handleCreateRole = async (e: React.FormEvent) => {
    e.preventDefault();
    const cleanName = newRoleName.trim();
    if (!cleanName || cleanName.length < 2) {
      setCreateErr('Role name is required (at least 2 characters).');
      return;
    }
    setCreatingRole(true);
    setCreateErr('');
    try {
      const created = await facilityAdminApi.createRbacRole({
        name: cleanName,
        description: newRoleDesc.trim() || undefined,
      });
      setIsCreateRoleOpen(false);
      setNewRoleName('');
      setNewRoleDesc('');
      setSuccessMsg(
        `Created role "${created.name}". Click Manage Permission to configure its access.`,
      );
      await loadRoles();
    } catch (err) {
      setCreateErr(
        err instanceof Error ? err.message : 'Failed to create role.',
      );
    } finally {
      setCreatingRole(false);
    }
  };

  const handleDeleteRole = async () => {
    if (!deleteTarget) return;
    setDeleting(true);
    setDeleteErr('');
    try {
      await facilityAdminApi.deleteRbacRole(deleteTarget.id);
      const removedName = deleteTarget.name;
      setDeleteTarget(null);
      setSuccessMsg(`Deleted role "${removedName}".`);
      await loadRoles();
    } catch (err) {
      setDeleteErr(
        err instanceof Error ? err.message : 'Unable to delete role.',
      );
    } finally {
      setDeleting(false);
    }
  };

  if (!isMainFacilityAdmin) {
    return null;
  }

  return (
    <div className="w-full space-y-4">
      {/* Header */}
      <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_4px_rgba(25,28,29,0.04)] overflow-hidden">
        <div className="h-1 bg-gradient-to-r from-[#5b14b8] via-[#7c3aed] to-[#a78bfa]" />
        <div className="px-5 py-4 sm:px-6 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div className="min-w-0 space-y-0.5">
            <h1 className="text-xl sm:text-2xl font-bold tracking-tight text-[#191c1d]">
              Role-Based Access
            </h1>
            <p className="text-xs sm:text-sm text-[#60596c]">
              Manage facility roles and their permissions
              {data?.facilityName ? ` at ${data.facilityName}` : ''}.
            </p>
          </div>
          {isMainFacilityAdmin && (
            <div className="flex flex-wrap items-center gap-2 shrink-0">
              <button
                type="button"
                onClick={() => {
                  setCreateErr('');
                  setNewRoleName('');
                  setNewRoleDesc('');
                  setIsCreateRoleOpen(true);
                }}
                className="px-4 py-2 rounded-xl bg-[#f3efff] text-[#5b14b8] border border-[#d8cef0] text-sm font-semibold inline-flex items-center justify-center gap-2 hover:bg-[#e7ddff] hover:border-[#b9a1f2] transition-colors shrink-0 cursor-pointer"
              >
                <Plus size={16} />
                Create Role
              </button>
              <button
                type="button"
                onClick={() => setIsAddMemberOpen(true)}
                className="px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-sm font-semibold inline-flex items-center justify-center gap-2 shadow-sm hover:bg-[#491096] transition-colors shrink-0 cursor-pointer"
              >
                <UserPlus size={16} />
                Add Role
              </button>
            </div>
          )}
        </div>
      </div>

      {successMsg && (
        <div className="px-3.5 py-2.5 rounded-xl bg-emerald-50 border border-emerald-200 text-xs text-emerald-700 font-medium flex items-center justify-between gap-2">
          <div className="flex items-center gap-2 min-w-0">
            <CheckCircle2 size={15} className="shrink-0" />
            <span className="truncate">{successMsg}</span>
          </div>
          <button
            type="button"
            onClick={() => setSuccessMsg('')}
            className="p-0.5 rounded-md text-emerald-600 hover:bg-emerald-100 shrink-0 cursor-pointer"
            aria-label="Dismiss message"
          >
            <X size={14} />
          </button>
        </div>
      )}
      {error && (
        <div className="px-3.5 py-2.5 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 font-medium flex items-center justify-between gap-2">
          <div className="flex items-center gap-2 min-w-0">
            <AlertCircle size={15} className="shrink-0" />
            <span className="break-words">{error}</span>
          </div>
          <button
            type="button"
            onClick={() => setError('')}
            className="p-0.5 rounded-md text-red-600 hover:bg-red-100 shrink-0 cursor-pointer"
            aria-label="Dismiss error"
          >
            <X size={14} />
          </button>
        </div>
      )}

      {/* Facility Roles Table */}
      <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-[0_1px_3px_rgba(25,28,29,0.03)] overflow-hidden">
        <div className="px-5 py-3 border-b border-[#f1edf7] flex flex-col sm:flex-row sm:items-center justify-between gap-2.5">
          <div className="text-sm font-bold text-[#191c1d]">
            Facility Roles ({filteredRoles.length})
          </div>
          <div className="relative w-full sm:w-64">
            <Search
              size={14}
              className="absolute left-3 top-1/2 -translate-y-1/2 text-[#7a7583]"
            />
            <input
              type="text"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              placeholder="Search roles..."
              className="w-full pl-8 pr-3 py-1.5 rounded-xl border border-[#d6cfe3] bg-white text-xs text-[#191c1d] placeholder:text-[#9c95a8] focus:outline-none focus:border-[#5b14b8]"
            />
          </div>
        </div>

        {loading ? (
          <div className="p-8 flex items-center justify-center gap-2 text-sm text-[#7a7583]">
            <Loader2 size={16} className="animate-spin text-[#5b14b8]" />
            Loading roles...
          </div>
        ) : filteredRoles.length === 0 ? (
          <div className="p-8 text-center text-sm text-[#7a7583]">
            No roles match your search.
          </div>
        ) : (
          <>
            {/* Desktop Table */}
            <div className="hidden lg:block overflow-x-auto overflow-y-auto max-h-[calc(100vh-260px)] min-h-[180px]">
              <table className="w-full text-sm">
                <thead className="sticky top-0 z-10 bg-[#f9f7fc] text-[#60596c] uppercase text-[11px] tracking-wide border-b border-[#e8e4ef]">
                  <tr>
                    <th className="px-4 py-3 text-left font-semibold whitespace-nowrap min-w-[160px]">
                      Role Name
                    </th>
                    <th className="px-4 py-3 text-left font-semibold w-full">
                      Description
                    </th>
                    <th className="px-3 py-3 text-center font-semibold whitespace-nowrap w-px">
                      Members
                    </th>
                    <th className="px-3 py-3 text-left font-semibold whitespace-nowrap w-px">
                      Access Status
                    </th>
                    <th className="px-4 py-3 text-right font-semibold whitespace-nowrap w-px">
                      Actions
                    </th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#f1edf7]">
                  {filteredRoles.map((role) => (
                    <tr key={role.id} className="hover:bg-[#faf8ff] transition-colors">
                      <td className="px-4 py-3 font-semibold text-[#191c1d] align-middle whitespace-nowrap">
                        <span className="inline-flex items-center gap-1.5 max-w-[240px]">
                          {role.isProtected && (
                            <ShieldCheck size={15} className="text-[#5b14b8] shrink-0" />
                          )}
                          <span className="truncate" title={role.name}>
                            {role.name}
                          </span>
                        </span>
                      </td>
                      <td
                        className="px-4 py-3 text-xs text-[#60596c] align-middle leading-relaxed break-words"
                        title={role.isProtected ? 'Full Access' : role.description || 'Custom Permissions'}
                      >
                        <span className="line-clamp-2">
                          {role.isProtected
                            ? 'Full Access'
                            : role.description || 'Custom Permissions'}
                        </span>
                      </td>
                      <td className="px-3 py-3 text-center align-middle whitespace-nowrap">
                        <button
                          type="button"
                          onClick={() => setViewingMembersRole(role)}
                          title={`View ${role.memberCount} ${role.memberCount === 1 ? 'member' : 'members'} assigned to ${role.name}`}
                          aria-label={`View ${role.memberCount} ${role.memberCount === 1 ? 'member' : 'members'}`}
                          className="inline-flex items-center justify-center gap-2 h-9 min-w-[116px] px-3.5 py-2 rounded-lg border border-[#b9a0ec] bg-[#f3edff] text-xs font-medium text-[#4c0da3] shadow-[0_1px_2px_rgba(91,20,184,0.08)] hover:bg-[#e4d5ff] hover:border-[#6d28d9] hover:text-[#3b0780] hover:shadow-[0_2px_5px_rgba(91,20,184,0.16)] active:bg-[#d6bfff] active:scale-[0.97] active:shadow-none focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#5b14b8] focus-visible:ring-offset-2 cursor-pointer transition-all duration-150"
                        >
                          <Users size={15} className="shrink-0" aria-hidden="true" />
                          <span className="tabular-nums whitespace-nowrap">
                            {role.memberCount} {role.memberCount === 1 ? 'Member' : 'Members'}
                          </span>
                        </button>
                      </td>
                      <td className="px-3 py-3 align-middle whitespace-nowrap">
                        {role.isProtected ? (
                          <span className="inline-flex items-center px-2.5 py-1 rounded-full text-[11px] font-semibold bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc]">
                            Protected
                          </span>
                        ) : (
                          <span className="inline-flex items-center px-2.5 py-1 rounded-full text-[11px] font-semibold bg-emerald-50 text-emerald-700 border border-emerald-200">
                            Active ({role.permissions.length}/{modules.length})
                          </span>
                        )}
                      </td>
                      <td className="px-4 py-3 text-right align-middle whitespace-nowrap">
                        {role.isProtected ? (
                          <span className="text-xs font-medium text-[#7a7583]">
                            Not Editable
                          </span>
                        ) : (
                          <div className="inline-flex items-center justify-end gap-2">
                            <button
                              type="button"
                              onClick={() => openManagePermissions(role)}
                              className="px-3 py-1.5 rounded-lg bg-[#5b14b8] text-white text-xs font-semibold hover:bg-[#491096] active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#5b14b8] focus-visible:ring-offset-1 cursor-pointer transition-all"
                            >
                              Manage Permission
                            </button>
                            {!role.isSystem && (
                              <button
                                type="button"
                                onClick={() => {
                                  setDeleteErr('');
                                  setDeleteTarget(role);
                                }}
                                title={
                                  role.memberCount > 0
                                    ? `Cannot delete: ${role.memberCount} active member(s) assigned`
                                    : `Delete role ${role.name}`
                                }
                                className="h-8 w-8 inline-flex items-center justify-center rounded-lg border border-red-200 text-red-600 hover:bg-red-50 hover:border-red-300 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-red-400 focus-visible:ring-offset-1 cursor-pointer transition-colors"
                                aria-label={`Delete ${role.name}`}
                              >
                                <Trash2 size={14} />
                              </button>
                            )}
                          </div>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>

            {/* Tablet & Mobile Card List */}
            <div className="lg:hidden divide-y divide-[#f1edf7] max-h-[calc(100vh-260px)] overflow-y-auto">
              {filteredRoles.map((role) => (
                <div key={role.id} className="p-4 space-y-3 hover:bg-[#faf8ff] transition-colors">
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0">
                      <div className="font-semibold text-sm text-[#191c1d] flex items-center gap-1.5">
                        {role.isProtected && (
                          <ShieldCheck size={15} className="text-[#5b14b8] shrink-0" />
                        )}
                        <span className="break-words">{role.name}</span>
                      </div>
                      <p className="text-xs text-[#60596c] mt-0.5 leading-snug">
                        {role.isProtected
                          ? 'Full Access'
                          : role.description || 'Custom Permissions'}
                      </p>
                    </div>
                    {role.isProtected ? (
                      <span className="inline-flex items-center px-2.5 py-1 rounded-full text-[11px] font-semibold bg-[#f3efff] text-[#5b14b8] border border-[#e5dafc] shrink-0">
                        Protected
                      </span>
                    ) : (
                      <span className="inline-flex items-center px-2.5 py-1 rounded-full text-[11px] font-semibold bg-emerald-50 text-emerald-700 border border-emerald-200 shrink-0">
                        Active ({role.permissions.length}/{modules.length})
                      </span>
                    )}
                  </div>

                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <button
                      type="button"
                      onClick={() => setViewingMembersRole(role)}
                      title={`View ${role.memberCount} ${role.memberCount === 1 ? 'member' : 'members'} assigned to ${role.name}`}
                      aria-label={`View ${role.memberCount} ${role.memberCount === 1 ? 'member' : 'members'}`}
                      className="inline-flex items-center justify-center gap-2 min-h-[40px] min-w-[116px] px-3.5 py-2 rounded-lg border border-[#b9a0ec] bg-[#f3edff] text-xs font-medium text-[#4c0da3] shadow-[0_1px_2px_rgba(91,20,184,0.08)] hover:bg-[#e4d5ff] hover:border-[#6d28d9] hover:text-[#3b0780] hover:shadow-[0_2px_5px_rgba(91,20,184,0.16)] active:bg-[#d6bfff] active:scale-[0.97] active:shadow-none focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#5b14b8] focus-visible:ring-offset-2 cursor-pointer transition-all duration-150"
                    >
                      <Users size={15} className="shrink-0" aria-hidden="true" />
                      <span className="tabular-nums whitespace-nowrap">
                        {role.memberCount} {role.memberCount === 1 ? 'Member' : 'Members'}
                      </span>
                    </button>

                    {role.isProtected ? (
                      <span className="text-xs font-medium text-[#7a7583]">
                        Not Editable
                      </span>
                    ) : (
                      <div className="inline-flex items-center gap-2">
                        <button
                          type="button"
                          onClick={() => openManagePermissions(role)}
                          className="px-3 py-1.5 rounded-lg bg-[#5b14b8] text-white text-xs font-semibold hover:bg-[#491096] active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#5b14b8] focus-visible:ring-offset-1 cursor-pointer transition-all"
                        >
                          Manage Permission
                        </button>
                        {!role.isSystem && (
                          <button
                            type="button"
                            onClick={() => {
                              setDeleteErr('');
                              setDeleteTarget(role);
                            }}
                            title={
                              role.memberCount > 0
                                ? `Cannot delete: ${role.memberCount} active member(s) assigned`
                                : `Delete role ${role.name}`
                            }
                            className="h-8 w-8 inline-flex items-center justify-center rounded-lg border border-red-200 text-red-600 hover:bg-red-50 hover:border-red-300 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-red-400 focus-visible:ring-offset-1 cursor-pointer transition-colors"
                            aria-label={`Delete ${role.name}`}
                          >
                            <Trash2 size={14} />
                          </button>
                        )}
                      </div>
                    )}
                  </div>
                </div>
              ))}
            </div>
          </>
        )}
      </div>

      {/* Create Role Modal */}
      {isCreateRoleOpen && (
        <div className="fixed inset-0 z-50 bg-black/45 flex items-center justify-center p-4">
          <form
            onSubmit={handleCreateRole}
            className="bg-white rounded-2xl border border-[#e8e4ef] shadow-2xl w-full max-w-md overflow-hidden"
          >
            <div className="px-6 py-4 border-b border-[#f1edf7] flex items-center justify-between gap-3">
              <h3 className="text-base font-bold text-[#191c1d]">Create Custom Role</h3>
              <button
                type="button"
                onClick={() => !creatingRole && setIsCreateRoleOpen(false)}
                className="p-1.5 rounded-lg text-[#7a7583] hover:bg-[#f3efff]"
                aria-label="Close modal"
              >
                <X size={18} />
              </button>
            </div>
            <div className="p-6 space-y-4">
              {createErr && (
                <div className="p-3 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 flex items-center gap-2">
                  <AlertCircle size={15} className="shrink-0" />
                  <span>{createErr}</span>
                </div>
              )}
              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">
                  Role Name *
                </label>
                <input
                  type="text"
                  value={newRoleName}
                  onChange={(e) => setNewRoleName(e.target.value)}
                  placeholder="e.g., Receptionist, Accountant, HR Manager"
                  maxLength={80}
                  className="w-full px-3.5 py-2.5 rounded-xl border border-[#d6cfe3] text-sm focus:outline-none focus:border-[#5b14b8]"
                  autoFocus
                />
              </div>
              <div>
                <label className="block text-xs font-semibold text-[#494552] mb-1">
                  Description (Optional)
                </label>
                <textarea
                  value={newRoleDesc}
                  onChange={(e) => setNewRoleDesc(e.target.value)}
                  placeholder="Brief description of this role's responsibilities"
                  maxLength={300}
                  rows={3}
                  className="w-full px-3.5 py-2.5 rounded-xl border border-[#d6cfe3] text-sm focus:outline-none focus:border-[#5b14b8]"
                />
              </div>
            </div>
            <div className="px-6 py-4 border-t border-[#f1edf7] bg-[#faf8ff] flex justify-end gap-2.5">
              <button
                type="button"
                disabled={creatingRole}
                onClick={() => setIsCreateRoleOpen(false)}
                className="px-4 py-2 rounded-xl border border-[#d6cfe3] bg-white text-xs font-semibold text-[#494552] hover:bg-[#f3efff] disabled:opacity-50"
              >
                Cancel
              </button>
              <button
                type="submit"
                disabled={creatingRole}
                className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-xs font-semibold hover:bg-[#491096] disabled:opacity-60"
              >
                {creatingRole ? <Loader2 size={14} className="animate-spin" /> : <Save size={14} />}
                {creatingRole ? 'Saving...' : 'Save Role'}
              </button>
            </div>
          </form>
        </div>
      )}

      {/* Manage Permissions Modal */}
      {editingRole && (
        <div className="fixed inset-0 z-50 bg-black/45 flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-2xl w-full max-w-lg max-h-[90vh] flex flex-col overflow-hidden">
            <div className="px-6 py-4 border-b border-[#f1edf7] flex items-center justify-between gap-3">
              <div className="min-w-0">
                <h3 className="text-base font-bold text-[#191c1d] truncate">
                  Manage Permission — {editingRole.name}
                </h3>
                <p className="text-xs text-[#60596c]">
                  Changes apply only after clicking Save Permissions.
                </p>
              </div>
              <button
                type="button"
                onClick={() => !savingPerms && setEditingRole(null)}
                className="p-1.5 rounded-lg text-[#7a7583] hover:bg-[#f3efff]"
                aria-label="Close modal"
              >
                <X size={18} />
              </button>
            </div>

            <div className="p-6 overflow-y-auto flex-1 space-y-3">
              {permErr && (
                <div className="p-3 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700 font-medium flex items-center gap-2">
                  <AlertCircle size={15} className="shrink-0" />
                  <span>{permErr}</span>
                </div>
              )}

              <div className="rounded-xl border border-[#e8e4ef] overflow-hidden">
                <div className="px-4 py-2 bg-[#f9f7fc] border-b border-[#e8e4ef] flex items-center justify-between text-[11px] font-semibold uppercase tracking-wide text-[#60596c]">
                  <span>Module Name</span>
                  <span>Access</span>
                </div>
                <div className="divide-y divide-[#f1edf7]">
                  {modules.map((mod) => {
                    const checked = selectedPerms.has(mod.key);
                    return (
                      <label
                        key={mod.key}
                        className="px-4 py-2.5 flex items-center justify-between cursor-pointer hover:bg-[#faf8ff] transition-colors"
                      >
                        <span className="text-sm font-medium text-[#191c1d]">
                          {mod.label}
                        </span>
                        <input
                          type="checkbox"
                          checked={checked}
                          onChange={() => toggleModule(mod.key)}
                          className="h-4 w-4 rounded border-[#cfc8dc] text-[#5b14b8] focus:ring-[#5b14b8] cursor-pointer"
                        />
                      </label>
                    );
                  })}
                </div>
              </div>
              <p className="text-[11px] text-[#7a7583]">
                Profile and Sign Out remain accessible for the logged-in user.
              </p>
            </div>

            <div className="px-6 py-4 border-t border-[#f1edf7] flex items-center justify-end gap-2.5 bg-[#faf8ff]">
              <button
                type="button"
                disabled={savingPerms}
                onClick={() => setEditingRole(null)}
                className="px-4 py-2 rounded-xl border border-[#d6cfe3] bg-white text-xs font-semibold text-[#494552] hover:bg-[#f3efff] disabled:opacity-50"
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={savingPerms}
                onClick={handleSavePermissions}
                className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[#5b14b8] text-white text-xs font-semibold hover:bg-[#491096] disabled:opacity-60"
              >
                {savingPerms ? <Loader2 size={14} className="animate-spin" /> : <Save size={14} />}
                {savingPerms ? 'Saving...' : 'Save Permissions'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Delete Role Warning / Confirmation Modal */}
      {deleteTarget && (
        <div className="fixed inset-0 z-50 bg-black/45 flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl border border-[#e8e4ef] shadow-2xl w-full max-w-sm p-5 space-y-4">
            <h3 className="text-base font-bold text-[#191c1d]">
              Delete Role — {deleteTarget.name}
            </h3>
            {deleteTarget.memberCount > 0 ? (
              <div className="p-3 rounded-xl bg-amber-50 border border-amber-200 text-xs text-amber-900">
                This role is currently assigned to <strong>{deleteTarget.memberCount}</strong> active member(s) and cannot be deleted until members are reassigned.
              </div>
            ) : (
              <p className="text-xs text-[#60596c]">
                Are you sure you want to delete the custom role <strong>{deleteTarget.name}</strong>? Existing users and clinical records will not be affected.
              </p>
            )}
            {deleteErr && (
              <div className="p-3 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700">
                {deleteErr}
              </div>
            )}
            <div className="flex justify-end gap-2">
              <button
                type="button"
                disabled={deleting}
                onClick={() => setDeleteTarget(null)}
                className="px-3.5 py-2 rounded-xl border border-[#d6cfe3] text-xs font-semibold text-[#494552]"
              >
                Close
              </button>
              {deleteTarget.memberCount === 0 && (
                <button
                  type="button"
                  disabled={deleting}
                  onClick={handleDeleteRole}
                  className="px-3.5 py-2 rounded-xl bg-red-600 text-white text-xs font-semibold hover:bg-red-700 disabled:opacity-60"
                >
                  {deleting ? 'Deleting...' : 'Delete Role'}
                </button>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Existing Add Role Modal (now loads all active system + custom roles) */}
      {isMainFacilityAdmin && (
        <FacilityAdminAddRoleModal
          isOpen={isAddMemberOpen}
          facilityName={data?.facilityName || me?.facility?.name || 'Facility'}
          onClose={() => setIsAddMemberOpen(false)}
          onSuccess={(successText) => {
            setError('');
            setSuccessMsg(successText);
            void loadRoles();
          }}
        />
      )}
      {/* Role Members Profile Popup */}
      {isMainFacilityAdmin && (
        <FacilityRoleMembersModal
          role={viewingMembersRole}
          onClose={() => setViewingMembersRole(null)}
        />
      )}
    </div>
  );
};

export default FacilityAdminRbacPage;
