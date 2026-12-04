import React, { useState, useEffect } from 'react';
import { useTranslation } from 'react-i18next';
import {
  Menu,
  Search,
  Plus,
  PawPrint,
  Syringe,
  Trash2,
  X,
  Check,
  AlertTriangle,
  Loader2,
  Filter,
  Tag,
  Calendar,
  Clock,
  User,
  Stethoscope,
  Eye,
  ShieldCheck,
  RefreshCw,
} from 'lucide-react';

import '../dashboard/AdminDashboard.css';
import '../patients/AdminPatientDirectory.css';

import AdminSidebar from '../common/AdminSidebar';
import AdminProfileAvatar from '../common/AdminProfileAvatar';
import {
  petService,
  type PetRecord,
  type PetVaccination,
  type CreatePetDto,
  type AddVaccinationDto,
  type PetSpecies,
  type VeterinaryAppointmentItem,
} from '../../services/petService';

export interface AdminPetDirectoryProps {
  onNavigate?: (path: string) => void;
  onLogout?: () => void;
}

export const AdminPetDirectory: React.FC<AdminPetDirectoryProps> = ({
  onNavigate,
  onLogout,
}) => {
  const { t } = useTranslation();

  // Navigation and Layout state
  const [isDrawerOpen, setIsDrawerOpen] = useState(false);
  const [activeTab, setActiveTab] = useState<'pets' | 'appointments' | 'vaccines'>('pets');
  const [toastMessage, setToastMessage] = useState<string | null>(null);

  // Pets state
  const [pets, setPets] = useState<PetRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState('');
  const [speciesFilter, setSpeciesFilter] = useState('ALL');

  // Appointments state
  const [appointments, setAppointments] = useState<VeterinaryAppointmentItem[]>([]);
  const [loadingAppointments, setLoadingAppointments] = useState(false);
  const [appointmentStatusFilter, setAppointmentStatusFilter] = useState('ALL');
  const [appointmentSearch, setAppointmentSearch] = useState('');

  // Species state
  const [speciesList, setSpeciesList] = useState<PetSpecies[]>([]);
  const [isSpeciesModalOpen, setIsSpeciesModalOpen] = useState(false);
  const [allSpecies, setAllSpecies] = useState<PetSpecies[]>([]);
  const [newSpeciesName, setNewSpeciesName] = useState('');
  const [newSpeciesLabel, setNewSpeciesLabel] = useState('');
  const [speciesSubmitting, setSpeciesSubmitting] = useState(false);
  const [speciesError, setSpeciesError] = useState<string | null>(null);

  // Modals state
  const [isRegisterOpen, setIsRegisterOpen] = useState(false);
  const [isVaccinationsOpen, setIsVaccinationsOpen] = useState(false);
  const [selectedPet, setSelectedPet] = useState<PetRecord | null>(null);
  const [selectedPetDetail, setSelectedPetDetail] = useState<PetRecord | null>(null);
  const [selectedAppointmentDetail, setSelectedAppointmentDetail] = useState<VeterinaryAppointmentItem | null>(null);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [modalError, setModalError] = useState<string | null>(null);

  // Register form state
  const [newPet, setNewPet] = useState<CreatePetDto>({
    name: '',
    species: 'DOG',
    breed: '',
    age: undefined,
    dob: '',
    gender: 'MALE',
    weight: undefined,
    microchipId: '',
    ownerUserId: '',
    notes: '',
  });

  // Vaccination form state
  const [vaccinations, setVaccinations] = useState<PetVaccination[]>([]);
  const [newVac, setNewVac] = useState<AddVaccinationDto>({
    vaccineName: '',
    administeredDate: new Date().toISOString().split('T')[0],
    dueDate: '',
    batchNumber: '',
    veterinarian: '',
    clinicName: '',
    notes: '',
  });

  const triggerToast = (msg: string) => {
    setToastMessage(msg);
    setTimeout(() => setToastMessage(null), 3500);
  };

  const loadPets = async () => {
    setLoading(true);
    try {
      const res = await petService.listPets({
        search: search || undefined,
        species: speciesFilter !== 'ALL' ? speciesFilter : undefined,
        page: 1,
        limit: 100,
      });
      setPets(res.data || []);
    } catch (err: any) {
      console.error('Failed to load pets:', err);
    } finally {
      setLoading(false);
    }
  };

  const loadAppointments = async () => {
    setLoadingAppointments(true);
    try {
      const list = await petService.listVeterinaryAppointments({
        status: appointmentStatusFilter !== 'ALL' ? appointmentStatusFilter : undefined,
      });
      setAppointments(list || []);
    } catch (err: any) {
      console.error('Failed to load veterinary appointments:', err);
    } finally {
      setLoadingAppointments(false);
    }
  };

  const loadSpecies = async () => {
    try {
      const list = await petService.getActiveSpecies();
      setSpeciesList(list);
      if (list.length > 0 && !newPet.species) {
        setNewPet((prev) => ({ ...prev, species: list[0].name }));
      }
    } catch (err: any) {
      console.error('Failed to load active species:', err);
    }
  };

  const loadAllSpecies = async () => {
    try {
      const list = await petService.getAllSpecies();
      setAllSpecies(list);
    } catch (err: any) {
      console.error('Failed to load all species:', err);
    }
  };

  useEffect(() => {
    loadPets();
    loadAppointments();
    loadSpecies();
  }, [speciesFilter]);

  useEffect(() => {
    if (activeTab === 'appointments') {
      loadAppointments();
    }
  }, [activeTab, appointmentStatusFilter]);

  const handleAddSpecies = async (e: React.FormEvent) => {
    e.preventDefault();
    setSpeciesError(null);
    const nameTrimmed = newSpeciesName.trim().toUpperCase();
    const labelTrimmed = newSpeciesLabel.trim();
    if (!nameTrimmed || !labelTrimmed) {
      setSpeciesError('Please provide both species code and display label.');
      return;
    }
    if (allSpecies.some((s) => s.name.toUpperCase() === nameTrimmed)) {
      setSpeciesError(`Species code '${nameTrimmed}' already exists.`);
      return;
    }
    setSpeciesSubmitting(true);
    try {
      await petService.createSpecies({ name: nameTrimmed, label: labelTrimmed });
      setNewSpeciesName('');
      setNewSpeciesLabel('');
      triggerToast(`Species '${labelTrimmed}' added successfully`);
      await loadAllSpecies();
      await loadSpecies();
    } catch (err: any) {
      setSpeciesError(err.message || 'Failed to add species');
    } finally {
      setSpeciesSubmitting(false);
    }
  };

  const handleToggleSpecies = async (id: string, currentLabel: string) => {
    try {
      const updated = await petService.toggleSpecies(id);
      triggerToast(`Species '${currentLabel}' is now ${updated.isActive ? 'Active' : 'Inactive'}`);
      await loadAllSpecies();
      await loadSpecies();
    } catch (err: any) {
      console.error('Failed to toggle species:', err);
    }
  };

  const handleSearchSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    loadPets();
  };

  const handleRegisterPet = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!newPet.name || !newPet.ownerUserId) {
      setModalError('Pet name and Owner User ID are required.');
      return;
    }
    setIsSubmitting(true);
    setModalError(null);
    try {
      await petService.createPet(newPet);
      setIsRegisterOpen(false);
      setNewPet({
        name: '',
        species: 'DOG',
        breed: '',
        age: undefined,
        dob: '',
        gender: 'MALE',
        weight: undefined,
        microchipId: '',
        ownerUserId: '',
        notes: '',
      });
      triggerToast('Companion animal registered successfully in Pet Health Vault.');
      loadPets();
    } catch (err: any) {
      setModalError(err?.message || 'Failed to register pet.');
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleOpenVaccinations = async (pet: PetRecord) => {
    setSelectedPet(pet);
    setIsVaccinationsOpen(true);
    try {
      const list = await petService.getVaccinations(pet.id);
      setVaccinations(list || []);
    } catch (err) {
      setVaccinations(pet.vaccinations || []);
    }
  };

  const handleAddVaccination = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedPet || !newVac.vaccineName || !newVac.administeredDate) {
      return;
    }
    setIsSubmitting(true);
    try {
      const v = await petService.addVaccination(selectedPet.id, newVac);
      setVaccinations([v, ...vaccinations]);
      setNewVac({
        vaccineName: '',
        administeredDate: new Date().toISOString().split('T')[0],
        dueDate: '',
        batchNumber: '',
        veterinarian: '',
        clinicName: '',
        notes: '',
      });
      triggerToast('Vaccination recorded successfully.');
      loadPets();
    } catch (err: any) {
      alert(err?.message || 'Failed to add vaccination.');
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleDeletePet = async (petId: string, name: string) => {
    if (!window.confirm(`Are you sure you want to remove ${name} from Pet Health Vault?`)) {
      return;
    }
    try {
      await petService.deletePet(petId);
      triggerToast(`${name} removed from registry.`);
      loadPets();
      loadAppointments();
    } catch (err: any) {
      alert(err?.message || 'Failed to remove pet.');
    }
  };

  // KPIs
  const totalPets = pets.length;
  const totalDogs = pets.filter((p) => p.species?.toUpperCase() === 'DOG').length;
  const totalCats = pets.filter((p) => p.species?.toUpperCase() === 'CAT').length;
  const totalVaccinations = pets.reduce((acc, p) => acc + (p.vaccinations?.length || 0), 0);
  const upcomingAppointmentsCount = appointments.filter(
    (a) => a.status === 'SCHEDULED' || a.status === 'CONFIRMED'
  ).length;

  // Filtered Appointments
  const filteredAppointments = appointments.filter((apt) => {
    if (!appointmentSearch.trim()) return true;
    const q = appointmentSearch.toLowerCase();
    const petName = apt.pet?.name?.toLowerCase() || '';
    const docName = (apt.doctor?.lastName || '').toLowerCase();
    const patName = (apt.patient?.lastName || '').toLowerCase();
    const aptNum = (apt.appointmentNumber || '').toLowerCase();
    return petName.includes(q) || docName.includes(q) || patName.includes(q) || aptNum.includes(q);
  });

  // Flat Vaccinations List
  const allVaccinationsList = pets.flatMap((p) =>
    (p.vaccinations || []).map((v) => ({
      ...v,
      petName: p.name,
      petSpecies: p.species,
      petBreed: p.breed,
      ownerUserId: p.ownerUserId,
    }))
  );

  return (
    <div className="careid-dashboard-shell">
      <AdminSidebar
        activeNav="pets"
        isDrawerOpen={isDrawerOpen}
        onCloseDrawer={() => setIsDrawerOpen(false)}
        onNavigate={onNavigate}
        onLogout={onLogout}
      />

      <div className="careid-main-wrapper">
        {/* Header */}
        <header className="careid-top-navbar">
          <div className="careid-header-left">
            <button
              type="button"
              className="md:hidden p-2 rounded-lg text-slate-600 hover:bg-slate-100"
              onClick={() => setIsDrawerOpen(true)}
              aria-label="Toggle Navigation Drawer"
            >
              <Menu size={22} />
            </button>
            <div className="flex items-center gap-2 text-xs text-slate-500 font-medium">
              <span>{t('dashboard.nav.dashboard', 'Dashboard')}</span>
              <span>/</span>
              <span className="text-slate-800 font-semibold flex items-center gap-1">
                <PawPrint className="size-3.5 text-[#28006d]" />
                Pet Health Vault
              </span>
            </div>
          </div>

          <div className="careid-header-right flex items-center gap-3">
            <button
              type="button"
              onClick={() => {
                loadPets();
                loadAppointments();
                triggerToast('Registry refreshed');
              }}
              title="Refresh Data"
              className="p-2 text-slate-500 hover:text-slate-800 hover:bg-slate-100 rounded-lg transition-colors"
            >
              <RefreshCw className="size-4" />
            </button>
            <AdminProfileAvatar />
          </div>
        </header>

        {/* Content Body */}
        <main className="p-4 sm:p-6 space-y-6 max-w-7xl mx-auto w-full overflow-y-auto flex-1">
          {/* Title & Primary Action */}
          <div className="flex flex-col sm:flex-row items-start sm:items-center justify-between gap-4">
            <div>
              <h1 className="text-2xl font-bold text-slate-900 flex items-center gap-2.5">
                <PawPrint className="size-6 text-[#28006d]" />
                Companion Animal Health Vault & Veterinary Services
              </h1>
              <p className="text-xs text-slate-500 mt-0.5">
                Unified Pet Records, Veterinary Consultations, and Cross-Platform Immunization Management
              </p>
            </div>
            <div className="flex items-center gap-2.5">
              <button
                type="button"
                onClick={() => {
                  setSpeciesError(null);
                  loadAllSpecies();
                  setIsSpeciesModalOpen(true);
                }}
                className="inline-flex items-center gap-2 px-3.5 py-2.5 rounded-xl border border-slate-300 bg-white text-slate-700 text-xs font-semibold hover:bg-slate-50 shadow-sm transition-all"
              >
                <Tag className="size-4 text-[#28006d]" />
                <span>+ Manage Species</span>
              </button>
              <button
                type="button"
                onClick={() => {
                  setModalError(null);
                  setIsRegisterOpen(true);
                }}
                className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] shadow-sm transition-all"
              >
                <Plus className="size-4" />
                <span>Register Companion</span>
              </button>
            </div>
          </div>

          {/* 5 KPI Cards */}
          <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-5 gap-4">
            <div className="bg-white border border-slate-200 rounded-xl p-4 shadow-sm">
              <span className="text-xs font-medium text-slate-500 flex items-center gap-1.5">
                <PawPrint className="size-3.5 text-slate-400" />
                Total Registered
              </span>
              <p className="text-2xl font-bold text-slate-900 mt-1">{totalPets}</p>
              <p className="text-[11px] text-slate-400 mt-0.5">Active Companions</p>
            </div>
            <div className="bg-white border border-slate-200 rounded-xl p-4 shadow-sm">
              <span className="text-xs font-medium text-slate-500">Canines (Dogs)</span>
              <p className="text-2xl font-bold text-indigo-900 mt-1">{totalDogs}</p>
              <p className="text-[11px] text-slate-400 mt-0.5">Verified microchips</p>
            </div>
            <div className="bg-white border border-slate-200 rounded-xl p-4 shadow-sm">
              <span className="text-xs font-medium text-slate-500">Felines (Cats)</span>
              <p className="text-2xl font-bold text-purple-900 mt-1">{totalCats}</p>
              <p className="text-[11px] text-slate-400 mt-0.5">Verified microchips</p>
            </div>
            <div className="bg-white border border-slate-200 rounded-xl p-4 shadow-sm">
              <span className="text-xs font-medium text-slate-500 flex items-center gap-1.5">
                <Syringe className="size-3.5 text-emerald-500" />
                Vaccine Records
              </span>
              <p className="text-2xl font-bold text-emerald-700 mt-1">{totalVaccinations}</p>
              <p className="text-[11px] text-emerald-600 mt-0.5">Administered & tracked</p>
            </div>
            <div className="bg-gradient-to-br from-purple-50 to-indigo-50/70 border border-purple-200 rounded-xl p-4 shadow-sm">
              <span className="text-xs font-bold text-[#28006d] flex items-center gap-1.5">
                <Calendar className="size-3.5 text-[#28006d]" />
                Upcoming Vet Consults
              </span>
              <p className="text-2xl font-bold text-[#28006d] mt-1">{upcomingAppointmentsCount}</p>
              <p className="text-[11px] text-purple-700 font-medium mt-0.5">Active appointments</p>
            </div>
          </div>

          {/* Navigation Tabs */}
          <div className="flex items-center gap-1 border-b border-slate-200 overflow-x-auto">
            <button
              type="button"
              onClick={() => setActiveTab('pets')}
              className={`pb-3 px-4 text-xs font-bold border-b-2 flex items-center gap-2 transition-all whitespace-nowrap ${
                activeTab === 'pets'
                  ? 'border-[#28006d] text-[#28006d]'
                  : 'border-transparent text-slate-500 hover:text-slate-800'
              }`}
            >
              <PawPrint className="size-4" />
              <span>Companion Directory</span>
              <span className={`px-1.5 py-0.5 rounded-full text-[10px] font-semibold ${
                activeTab === 'pets' ? 'bg-[#28006d]/10 text-[#28006d]' : 'bg-slate-100 text-slate-600'
              }`}>
                {pets.length}
              </span>
            </button>
            <button
              type="button"
              onClick={() => setActiveTab('appointments')}
              className={`pb-3 px-4 text-xs font-bold border-b-2 flex items-center gap-2 transition-all whitespace-nowrap ${
                activeTab === 'appointments'
                  ? 'border-[#28006d] text-[#28006d]'
                  : 'border-transparent text-slate-500 hover:text-slate-800'
              }`}
            >
              <Calendar className="size-4" />
              <span>Veterinary Appointments</span>
              <span className={`px-1.5 py-0.5 rounded-full text-[10px] font-semibold ${
                activeTab === 'appointments' ? 'bg-purple-100 text-[#28006d]' : 'bg-slate-100 text-slate-600'
              }`}>
                {appointments.length}
              </span>
            </button>
            <button
              type="button"
              onClick={() => setActiveTab('vaccines')}
              className={`pb-3 px-4 text-xs font-bold border-b-2 flex items-center gap-2 transition-all whitespace-nowrap ${
                activeTab === 'vaccines'
                  ? 'border-[#28006d] text-[#28006d]'
                  : 'border-transparent text-slate-500 hover:text-slate-800'
              }`}
            >
              <Syringe className="size-4" />
              <span>Vaccination Records</span>
              <span className={`px-1.5 py-0.5 rounded-full text-[10px] font-semibold ${
                activeTab === 'vaccines' ? 'bg-emerald-100 text-emerald-800' : 'bg-slate-100 text-slate-600'
              }`}>
                {totalVaccinations}
              </span>
            </button>
          </div>

          {/* TAB 1: COMPANION DIRECTORY */}
          {activeTab === 'pets' && (
            <div className="space-y-4">
              {/* Filter & Search Bar */}
              <div className="bg-white border border-slate-200 rounded-xl p-4 shadow-sm flex flex-col sm:flex-row gap-3 items-center justify-between">
                <form onSubmit={handleSearchSubmit} className="relative flex-1 w-full">
                  <Search className="absolute left-3.5 top-1/2 -translate-y-1/2 size-4 text-slate-400" />
                  <input
                    type="text"
                    placeholder="Search by name, breed, or microchip ID..."
                    value={search}
                    onChange={(e) => setSearch(e.target.value)}
                    className="w-full pl-10 pr-4 py-2 border border-slate-200 rounded-lg text-xs focus:outline-none focus:ring-2 focus:ring-[#28006d]"
                  />
                </form>

                <div className="flex items-center gap-2 w-full sm:w-auto">
                  <Filter className="size-4 text-slate-400 shrink-0" />
                  <select
                    value={speciesFilter}
                    onChange={(e) => setSpeciesFilter(e.target.value)}
                    className="text-xs border border-slate-200 rounded-lg px-3 py-2 bg-white text-slate-700 focus:outline-none focus:ring-2 focus:ring-[#28006d]"
                  >
                    <option value="ALL">All Species</option>
                    {speciesList.map((s) => (
                      <option key={s.id} value={s.name}>
                        {s.label}
                      </option>
                    ))}
                  </select>
                </div>
              </div>

              {/* Pets Table */}
              <div className="bg-white border border-slate-200 rounded-xl shadow-sm overflow-hidden">
                {loading ? (
                  <div className="py-12 flex flex-col items-center justify-center gap-2 text-slate-400">
                    <Loader2 className="size-6 animate-spin text-[#28006d]" />
                    <span className="text-xs">Loading companion animal registry...</span>
                  </div>
                ) : pets.length === 0 ? (
                  <div className="py-16 text-center space-y-3">
                    <PawPrint className="size-10 text-slate-300 mx-auto" />
                    <h3 className="text-sm font-semibold text-slate-700">No companion animals found</h3>
                    <p className="text-xs text-slate-500 max-w-sm mx-auto">
                      No pets match the current search or filter criteria. Register a new pet using the button above.
                    </p>
                  </div>
                ) : (
                  <div className="overflow-x-auto">
                    <table className="w-full text-left border-collapse text-xs">
                      <thead>
                        <tr className="bg-slate-50 border-b border-slate-200 text-slate-600 font-semibold uppercase tracking-wider">
                          <th className="py-3 px-4">Companion Animal</th>
                          <th className="py-3 px-4">Guardian / Owner ID</th>
                          <th className="py-3 px-4">Microchip ID</th>
                          <th className="py-3 px-4">Age / Gender</th>
                          <th className="py-3 px-4">Weight</th>
                          <th className="py-3 px-4">Vaccinations</th>
                          <th className="py-3 px-4">Vet Appointments</th>
                          <th className="py-3 px-4 text-right">Actions</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-slate-100">
                        {pets.map((pet) => {
                          const petAppts = appointments.filter((a) => a.petId === pet.id);
                          return (
                            <tr key={pet.id} className="hover:bg-slate-50/70 transition-colors">
                              <td className="py-3.5 px-4">
                                <div className="flex items-center gap-3">
                                  <div className="size-9 rounded-full bg-purple-50 text-[#28006d] flex items-center justify-center font-bold text-sm shrink-0 border border-purple-100">
                                    <PawPrint className="size-4" />
                                  </div>
                                  <div>
                                    <p className="font-semibold text-slate-900">{pet.name}</p>
                                    <p className="text-[11px] text-slate-500">
                                      {pet.species} {pet.breed ? `• ${pet.breed}` : ''}
                                    </p>
                                  </div>
                                </div>
                              </td>
                              <td className="py-3.5 px-4 font-mono text-[11px] text-slate-600">
                                <div className="flex items-center gap-1.5">
                                  <User className="size-3 text-slate-400" />
                                  <span>{pet.ownerUserId ? `${pet.ownerUserId.slice(0, 12)}...` : '—'}</span>
                                </div>
                              </td>
                              <td className="py-3.5 px-4 font-mono text-[11px] text-slate-700">
                                {pet.microchipId ? (
                                  <span className="bg-slate-100 px-2 py-0.5 rounded text-slate-800">
                                    {pet.microchipId}
                                  </span>
                                ) : (
                                  <span className="text-slate-400 italic">Not chipped</span>
                                )}
                              </td>
                              <td className="py-3.5 px-4 text-slate-700">
                                {pet.age ? `${pet.age} yrs` : 'Unknown'} • {pet.gender || 'Unknown'}
                              </td>
                              <td className="py-3.5 px-4 text-slate-700">
                                {pet.weight ? `${pet.weight} kg` : '—'}
                              </td>
                              <td className="py-3.5 px-4">
                                <button
                                  type="button"
                                  onClick={() => handleOpenVaccinations(pet)}
                                  className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-[11px] font-semibold bg-emerald-50 text-emerald-700 border border-emerald-200 hover:bg-emerald-100 transition-colors"
                                >
                                  <Syringe className="size-3" />
                                  <span>{pet.vaccinations?.length || 0} Records</span>
                                </button>
                              </td>
                              <td className="py-3.5 px-4">
                                <button
                                  type="button"
                                  onClick={() => {
                                    setSelectedPetDetail(pet);
                                  }}
                                  className={`inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-[11px] font-semibold border transition-colors ${
                                    petAppts.length > 0
                                      ? 'bg-purple-50 text-[#28006d] border-purple-200 hover:bg-purple-100'
                                      : 'bg-slate-50 text-slate-500 border-slate-200'
                                  }`}
                                >
                                  <Calendar className="size-3" />
                                  <span>{petAppts.length} Booked</span>
                                </button>
                              </td>
                              <td className="py-3.5 px-4 text-right">
                                <div className="inline-flex items-center gap-1.5">
                                  <button
                                    type="button"
                                    onClick={() => setSelectedPetDetail(pet)}
                                    title="View Pet Dossier"
                                    className="p-1.5 rounded-lg text-slate-500 hover:text-[#28006d] hover:bg-purple-50 transition-colors"
                                  >
                                    <Eye className="size-4" />
                                  </button>
                                  <button
                                    type="button"
                                    onClick={() => handleOpenVaccinations(pet)}
                                    title="Manage Vaccinations"
                                    className="p-1.5 rounded-lg text-emerald-600 hover:text-emerald-800 hover:bg-emerald-50 transition-colors"
                                  >
                                    <Syringe className="size-4" />
                                  </button>
                                  <button
                                    type="button"
                                    onClick={() => handleDeletePet(pet.id, pet.name)}
                                    title="Delete Record"
                                    className="p-1.5 rounded-lg text-rose-500 hover:text-rose-700 hover:bg-rose-50 transition-colors"
                                  >
                                    <Trash2 className="size-4" />
                                  </button>
                                </div>
                              </td>
                            </tr>
                          );
                        })}
                      </tbody>
                    </table>
                  </div>
                )}
              </div>
            </div>
          )}

          {/* TAB 2: VETERINARY APPOINTMENTS */}
          {activeTab === 'appointments' && (
            <div className="space-y-4">
              {/* Filter & Search Bar */}
              <div className="bg-white border border-slate-200 rounded-xl p-4 shadow-sm flex flex-col sm:flex-row gap-3 items-center justify-between">
                <div className="relative flex-1 w-full">
                  <Search className="absolute left-3.5 top-1/2 -translate-y-1/2 size-4 text-slate-400" />
                  <input
                    type="text"
                    placeholder="Search by reference, pet, client, or veterinarian..."
                    value={appointmentSearch}
                    onChange={(e) => setAppointmentSearch(e.target.value)}
                    className="w-full pl-10 pr-4 py-2 border border-slate-200 rounded-lg text-xs focus:outline-none focus:ring-2 focus:ring-[#28006d]"
                  />
                </div>

                <div className="flex items-center gap-2 w-full sm:w-auto">
                  <Filter className="size-4 text-slate-400 shrink-0" />
                  <select
                    value={appointmentStatusFilter}
                    onChange={(e) => setAppointmentStatusFilter(e.target.value)}
                    className="text-xs border border-slate-200 rounded-lg px-3 py-2 bg-white text-slate-700 focus:outline-none focus:ring-2 focus:ring-[#28006d]"
                  >
                    <option value="ALL">All Statuses</option>
                    <option value="SCHEDULED">Scheduled</option>
                    <option value="CONFIRMED">Confirmed</option>
                    <option value="COMPLETED">Completed</option>
                    <option value="CANCELLED">Cancelled</option>
                  </select>
                </div>
              </div>

              {/* Veterinary Appointments Table */}
              <div className="bg-white border border-slate-200 rounded-xl shadow-sm overflow-hidden">
                {loadingAppointments ? (
                  <div className="py-12 flex flex-col items-center justify-center gap-2 text-slate-400">
                    <Loader2 className="size-6 animate-spin text-[#28006d]" />
                    <span className="text-xs">Loading veterinary consultations...</span>
                  </div>
                ) : filteredAppointments.length === 0 ? (
                  <div className="py-16 text-center space-y-3">
                    <Calendar className="size-10 text-slate-300 mx-auto" />
                    <h3 className="text-sm font-semibold text-slate-700">No veterinary appointments found</h3>
                    <p className="text-xs text-slate-500 max-w-sm mx-auto">
                      Appointments booked by patients through the CareID Veterinary network will appear here in real time.
                    </p>
                  </div>
                ) : (
                  <div className="overflow-x-auto">
                    <table className="w-full text-left border-collapse text-xs">
                      <thead>
                        <tr className="bg-slate-50 border-b border-slate-200 text-slate-600 font-semibold uppercase tracking-wider">
                          <th className="py-3 px-4">Reference / ID</th>
                          <th className="py-3 px-4">Companion Animal</th>
                          <th className="py-3 px-4">Guardian / Owner</th>
                          <th className="py-3 px-4">Veterinarian</th>
                          <th className="py-3 px-4">Consultation Service</th>
                          <th className="py-3 px-4">Schedule</th>
                          <th className="py-3 px-4">Status</th>
                          <th className="py-3 px-4 text-right">Action</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-slate-100">
                        {filteredAppointments.map((apt) => {
                          const statusColors: Record<string, string> = {
                            SCHEDULED: 'bg-blue-50 text-blue-700 border-blue-200',
                            CONFIRMED: 'bg-purple-50 text-[#28006d] border-purple-200',
                            COMPLETED: 'bg-emerald-50 text-emerald-700 border-emerald-200',
                            CANCELLED: 'bg-rose-50 text-rose-700 border-rose-200',
                          };
                          const badgeClass = statusColors[apt.status] || 'bg-slate-100 text-slate-700 border-slate-200';

                          return (
                            <tr key={apt.id} className="hover:bg-slate-50/70 transition-colors">
                              <td className="py-3.5 px-4 font-mono font-medium text-slate-900">
                                <div>
                                  <p className="text-[#28006d] font-bold">{apt.appointmentNumber || `#${apt.id.slice(0, 8)}`}</p>
                                  <p className="text-[10px] text-slate-400">{apt.type}</p>
                                </div>
                              </td>
                              <td className="py-3.5 px-4">
                                <div className="flex items-center gap-2">
                                  <div className="size-7 rounded-full bg-purple-50 text-[#28006d] flex items-center justify-center font-bold text-xs shrink-0">
                                    <PawPrint className="size-3.5" />
                                  </div>
                                  <div>
                                    <p className="font-semibold text-slate-900">{apt.pet?.name || 'Companion Animal'}</p>
                                    <p className="text-[11px] text-slate-500">
                                      {apt.pet?.species || 'Pet'} {apt.pet?.breed ? `• ${apt.pet.breed}` : ''}
                                    </p>
                                  </div>
                                </div>
                              </td>
                              <td className="py-3.5 px-4 text-slate-700">
                                <div>
                                  <p className="font-medium text-slate-900">
                                    {apt.patient ? `${apt.patient.firstName} ${apt.patient.lastName}` : 'CareID Patient'}
                                  </p>
                                  <p className="text-[11px] text-slate-500 font-mono">
                                    {apt.patient?.mrn || (apt.patient?.phone ? apt.patient.phone : apt.patientProfileId.slice(0, 8))}
                                  </p>
                                </div>
                              </td>
                              <td className="py-3.5 px-4 text-slate-700">
                                <div className="flex items-center gap-2">
                                  <Stethoscope className="size-3.5 text-indigo-600 shrink-0" />
                                  <div>
                                    <p className="font-medium text-slate-900">
                                      {apt.doctor ? `${apt.doctor.firstName} ${apt.doctor.lastName}` : 'Dr. Specialist, DVM'}
                                    </p>
                                    <p className="text-[11px] text-indigo-700 font-semibold">
                                      {apt.doctor?.specialization || 'Veterinary Medicine'}
                                    </p>
                                  </div>
                                </div>
                              </td>
                              <td className="py-3.5 px-4 text-slate-700">
                                <div>
                                  <p className="font-semibold text-slate-900">
                                    {apt.bookedServiceName || 'Veterinary Examination'}
                                  </p>
                                  <p className="text-[11px] font-bold text-emerald-700">
                                    {apt.bookedPrice ? `$${apt.bookedPrice.toFixed(2)} ${apt.bookedCurrency || 'USD'}` : 'Included'}
                                  </p>
                                </div>
                              </td>
                              <td className="py-3.5 px-4 text-slate-700">
                                <div>
                                  <p className="font-medium text-slate-900 flex items-center gap-1">
                                    <Calendar className="size-3 text-slate-400" />
                                    <span>{apt.appointmentDate}</span>
                                  </p>
                                  <p className="text-[11px] text-slate-500 flex items-center gap-1 mt-0.5">
                                    <Clock className="size-3 text-slate-400" />
                                    <span>{apt.startTime} ({apt.durationMinutes} min)</span>
                                  </p>
                                </div>
                              </td>
                              <td className="py-3.5 px-4">
                                <span className={`inline-flex items-center px-2.5 py-0.5 rounded-full text-[10px] font-bold border uppercase tracking-wider ${badgeClass}`}>
                                  {apt.status}
                                </span>
                              </td>
                              <td className="py-3.5 px-4 text-right">
                                <button
                                  type="button"
                                  onClick={() => setSelectedAppointmentDetail(apt)}
                                  className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border border-slate-200 bg-white text-slate-700 font-semibold hover:bg-slate-50 shadow-xs transition-colors"
                                >
                                  <Eye className="size-3.5 text-[#28006d]" />
                                  <span>Details</span>
                                </button>
                              </td>
                            </tr>
                          );
                        })}
                      </tbody>
                    </table>
                  </div>
                )}
              </div>
            </div>
          )}

          {/* TAB 3: VACCINATION REGISTRY */}
          {activeTab === 'vaccines' && (
            <div className="space-y-4">
              <div className="bg-white border border-slate-200 rounded-xl shadow-sm overflow-hidden">
                <div className="p-4 border-b border-slate-100 flex items-center justify-between">
                  <div>
                    <h3 className="text-sm font-bold text-slate-900 flex items-center gap-2">
                      <Syringe className="size-4 text-emerald-600" />
                      All Documented Veterinary Vaccinations
                    </h3>
                    <p className="text-xs text-slate-500">Comprehensive audit trail of administered companion inoculations</p>
                  </div>
                  <span className="px-3 py-1 rounded-full text-xs font-bold bg-emerald-50 text-emerald-700 border border-emerald-200">
                    {allVaccinationsList.length} Total Doses Administered
                  </span>
                </div>

                {allVaccinationsList.length === 0 ? (
                  <div className="py-16 text-center space-y-3">
                    <Syringe className="size-10 text-slate-300 mx-auto" />
                    <h3 className="text-sm font-semibold text-slate-700">No vaccination records documented</h3>
                    <p className="text-xs text-slate-500 max-w-sm mx-auto">
                      Use the &quot;Vaccinations&quot; action on any pet in the Companion Directory to record immunizations.
                    </p>
                  </div>
                ) : (
                  <div className="overflow-x-auto">
                    <table className="w-full text-left border-collapse text-xs">
                      <thead>
                        <tr className="bg-slate-50 border-b border-slate-200 text-slate-600 font-semibold uppercase tracking-wider">
                          <th className="py-3 px-4">Companion Animal</th>
                          <th className="py-3 px-4">Vaccine Name</th>
                          <th className="py-3 px-4">Administered Date</th>
                          <th className="py-3 px-4">Next Due Date</th>
                          <th className="py-3 px-4">Batch / Serial #</th>
                          <th className="py-3 px-4">Veterinarian / Clinic</th>
                          <th className="py-3 px-4">Verification</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-slate-100">
                        {allVaccinationsList.map((vac) => (
                          <tr key={vac.id} className="hover:bg-slate-50/70 transition-colors">
                            <td className="py-3.5 px-4 font-semibold text-slate-900">
                              <div className="flex items-center gap-2">
                                <PawPrint className="size-3.5 text-[#28006d]" />
                                <div>
                                  <p>{vac.petName}</p>
                                  <p className="text-[10px] text-slate-400 font-normal">{vac.petSpecies} {vac.petBreed ? `• ${vac.petBreed}` : ''}</p>
                                </div>
                              </div>
                            </td>
                            <td className="py-3.5 px-4 font-bold text-slate-900">
                              {vac.vaccineName}
                            </td>
                            <td className="py-3.5 px-4 text-slate-700">
                              {vac.administeredDate}
                            </td>
                            <td className="py-3.5 px-4 text-slate-700">
                              {vac.dueDate ? (
                                <span className="font-semibold text-indigo-700">{vac.dueDate}</span>
                              ) : (
                                <span className="text-slate-400">—</span>
                              )}
                            </td>
                            <td className="py-3.5 px-4 font-mono text-[11px] text-slate-600">
                              {vac.batchNumber ? (
                                <span className="bg-slate-100 px-2 py-0.5 rounded font-bold">
                                  {vac.batchNumber}
                                </span>
                              ) : (
                                '—'
                              )}
                            </td>
                            <td className="py-3.5 px-4 text-slate-700">
                              {vac.veterinarian ? `Dr. ${vac.veterinarian}` : (vac.clinicName || 'CareID Health Vault')}
                            </td>
                            <td className="py-3.5 px-4">
                              <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-bold bg-emerald-100 text-emerald-800">
                                <ShieldCheck className="size-3" />
                                <span>Verified</span>
                              </span>
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                )}
              </div>
            </div>
          )}
        </main>
      </div>

      {/* Pet Detail Modal Drawer */}
      {selectedPetDetail && (
        <div className="fixed inset-0 z-[1000] flex items-center justify-center bg-black/60 backdrop-blur-sm p-4 overflow-y-auto">
          <div className="bg-white rounded-2xl max-w-2xl w-full p-6 shadow-2xl space-y-5 animate-in fade-in zoom-in-95 max-h-[90vh] overflow-y-auto">
            <div className="flex items-center justify-between border-b pb-4">
              <div className="flex items-center gap-3">
                <div className="size-12 rounded-full bg-purple-50 text-[#28006d] flex items-center justify-center font-bold text-lg border border-purple-200">
                  <PawPrint className="size-6" />
                </div>
                <div>
                  <h3 className="text-lg font-bold text-slate-900 flex items-center gap-2">
                    {selectedPetDetail.name}
                    <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-[#28006d] text-white">
                      {selectedPetDetail.species}
                    </span>
                  </h3>
                  <p className="text-xs text-slate-500">
                    Microchip: <span className="font-mono font-semibold">{selectedPetDetail.microchipId || 'Not registered'}</span> • CareID Companion Record
                  </p>
                </div>
              </div>
              <button
                type="button"
                onClick={() => setSelectedPetDetail(null)}
                className="p-1.5 text-slate-400 hover:text-slate-600 rounded-lg hover:bg-slate-100"
              >
                <X className="size-5" />
              </button>
            </div>

            {/* Quick Profile Grid */}
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 bg-slate-50 p-3.5 rounded-xl border border-slate-200 text-xs">
              <div>
                <span className="text-slate-400 font-medium">Breed</span>
                <p className="font-semibold text-slate-900 mt-0.5">{selectedPetDetail.breed || 'Standard'}</p>
              </div>
              <div>
                <span className="text-slate-400 font-medium">Age & Gender</span>
                <p className="font-semibold text-slate-900 mt-0.5">
                  {selectedPetDetail.age ? `${selectedPetDetail.age} yrs` : 'Unknown'} • {selectedPetDetail.gender || 'Unknown'}
                </p>
              </div>
              <div>
                <span className="text-slate-400 font-medium">Weight</span>
                <p className="font-semibold text-slate-900 mt-0.5">
                  {selectedPetDetail.weight ? `${selectedPetDetail.weight} kg` : '—'}
                </p>
              </div>
              <div>
                <span className="text-slate-400 font-medium">Owner Account</span>
                <p className="font-mono text-[11px] font-semibold text-[#28006d] mt-0.5 truncate" title={selectedPetDetail.ownerUserId}>
                  {selectedPetDetail.ownerUserId.slice(0, 12)}...
                </p>
              </div>
            </div>

            {/* Associated Veterinary Consultations */}
            <div className="space-y-2">
              <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700 flex items-center gap-1.5">
                <Calendar className="size-3.5 text-[#28006d]" />
                Veterinary Consultations History
              </h4>
              {appointments.filter((a) => a.petId === selectedPetDetail.id).length === 0 ? (
                <div className="p-4 bg-slate-50 border border-slate-200 rounded-lg text-center text-xs text-slate-500 italic">
                  No consultation appointments booked for {selectedPetDetail.name} yet.
                </div>
              ) : (
                <div className="space-y-2 max-h-48 overflow-y-auto">
                  {appointments
                    .filter((a) => a.petId === selectedPetDetail.id)
                    .map((apt) => (
                      <div
                        key={apt.id}
                        className="p-3 bg-purple-50/50 border border-purple-100 rounded-lg flex items-center justify-between text-xs"
                      >
                        <div>
                          <p className="font-semibold text-slate-900">
                            {apt.bookedServiceName || 'Veterinary Consultation'}
                          </p>
                          <p className="text-[11px] text-slate-500">
                            {apt.appointmentDate} @ {apt.startTime} ({apt.durationMinutes} min) •{' '}
                            {apt.doctor ? `${apt.doctor.firstName} ${apt.doctor.lastName}` : 'Dr. Specialist'}
                          </p>
                        </div>
                        <div className="text-right">
                          <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-purple-100 text-[#28006d]">
                            {apt.status}
                          </span>
                          <p className="text-[10px] font-mono text-slate-400 mt-0.5">{apt.appointmentNumber}</p>
                        </div>
                      </div>
                    ))}
                </div>
              )}
            </div>

            {/* Immunization History */}
            <div className="space-y-2">
              <div className="flex items-center justify-between">
                <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700 flex items-center gap-1.5">
                  <Syringe className="size-3.5 text-emerald-600" />
                  Immunization History
                </h4>
                <button
                  type="button"
                  onClick={() => {
                    setSelectedPet(selectedPetDetail);
                    setIsVaccinationsOpen(true);
                  }}
                  className="text-[11px] font-bold text-emerald-700 hover:underline"
                >
                  + Add Vaccine
                </button>
              </div>
              {(!selectedPetDetail.vaccinations || selectedPetDetail.vaccinations.length === 0) ? (
                <div className="p-4 bg-slate-50 border border-slate-200 rounded-lg text-center text-xs text-slate-500 italic">
                  No immunizations recorded.
                </div>
              ) : (
                <div className="space-y-2 max-h-40 overflow-y-auto">
                  {selectedPetDetail.vaccinations.map((vac) => (
                    <div
                      key={vac.id}
                      className="p-2.5 bg-slate-50 border border-slate-200 rounded-lg flex items-center justify-between text-xs"
                    >
                      <div>
                        <p className="font-semibold text-slate-900">{vac.vaccineName}</p>
                        <p className="text-[11px] text-slate-500">
                          Date: {vac.administeredDate} {vac.dueDate ? `• Next Due: ${vac.dueDate}` : ''}
                        </p>
                      </div>
                      <span className="px-2 py-0.5 rounded text-[10px] font-mono bg-slate-200 text-slate-800">
                        {vac.batchNumber ? `Batch: ${vac.batchNumber}` : 'Verified'}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </div>

            <div className="flex items-center justify-end pt-3 border-t">
              <button
                type="button"
                onClick={() => setSelectedPetDetail(null)}
                className="px-4 py-2 font-semibold text-slate-700 bg-slate-100 hover:bg-slate-200 rounded-lg text-xs"
              >
                Close Dossier
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Appointment Detail Modal */}
      {selectedAppointmentDetail && (
        <div className="fixed inset-0 z-[1000] flex items-center justify-center bg-black/60 backdrop-blur-sm p-4 overflow-y-auto">
          <div className="bg-white rounded-2xl max-w-lg w-full p-6 shadow-2xl space-y-4 animate-in fade-in zoom-in-95 max-h-[90vh] overflow-y-auto">
            <div className="flex items-center justify-between border-b pb-3">
              <div>
                <h3 className="text-lg font-bold text-slate-900 flex items-center gap-2">
                  <Calendar className="size-5 text-[#28006d]" />
                  Veterinary Appointment Dossier
                </h3>
                <p className="text-xs text-slate-500 font-mono mt-0.5">
                  {selectedAppointmentDetail.appointmentNumber || selectedAppointmentDetail.id}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setSelectedAppointmentDetail(null)}
                className="p-1 text-slate-400 hover:text-slate-600 rounded-lg hover:bg-slate-100"
              >
                <X className="size-5" />
              </button>
            </div>

            <div className="space-y-3 text-xs">
              {/* Pet Info */}
              <div className="p-3.5 bg-purple-50/60 border border-purple-100 rounded-xl space-y-1.5">
                <span className="text-[10px] font-bold uppercase tracking-wider text-[#28006d]">
                  Companion Animal Patient
                </span>
                <div className="flex items-center gap-3">
                  <div className="size-8 rounded-full bg-[#28006d] text-white flex items-center justify-center font-bold">
                    <PawPrint className="size-4" />
                  </div>
                  <div>
                    <p className="font-bold text-slate-900 text-sm">
                      {selectedAppointmentDetail.pet?.name || 'Companion Animal'}
                    </p>
                    <p className="text-slate-600 text-[11px]">
                      {selectedAppointmentDetail.pet?.species || 'Pet'} • {selectedAppointmentDetail.pet?.breed || 'Standard'}
                    </p>
                  </div>
                </div>
              </div>

              {/* Client / Guardian Info */}
              <div className="p-3.5 bg-slate-50 border border-slate-200 rounded-xl space-y-1">
                <span className="text-[10px] font-bold uppercase tracking-wider text-slate-500">
                  Registered Guardian / Client
                </span>
                <p className="font-bold text-slate-900">
                  {selectedAppointmentDetail.patient
                    ? `${selectedAppointmentDetail.patient.firstName} ${selectedAppointmentDetail.patient.lastName}`
                    : 'CareID Registered Client'}
                </p>
                <p className="text-slate-500 font-mono text-[11px]">
                  MRN: {selectedAppointmentDetail.patient?.mrn || 'N/A'} • Phone: {selectedAppointmentDetail.patient?.phone || 'On File'}
                </p>
              </div>

              {/* Veterinarian Info */}
              <div className="p-3.5 bg-indigo-50/50 border border-indigo-100 rounded-xl space-y-1">
                <span className="text-[10px] font-bold uppercase tracking-wider text-indigo-700">
                  Attending Veterinarian
                </span>
                <p className="font-bold text-slate-900">
                  {selectedAppointmentDetail.doctor
                    ? `${selectedAppointmentDetail.doctor.firstName} ${selectedAppointmentDetail.doctor.lastName}`
                    : 'Dr. Emily Thorne, DVM'}
                </p>
                <p className="text-indigo-800 font-semibold text-[11px]">
                  Specialty: {selectedAppointmentDetail.doctor?.specialization || 'Veterinary Medicine'} • Reg: {selectedAppointmentDetail.doctor?.registrationNumber || 'VET-REG-606707'}
                </p>
              </div>

              {/* Consultation Details */}
              <div className="p-3.5 bg-slate-50 border border-slate-200 rounded-xl space-y-2">
                <span className="text-[10px] font-bold uppercase tracking-wider text-slate-500">
                  Consultation Scope & Schedule
                </span>
                <div className="grid grid-cols-2 gap-2 text-slate-700">
                  <div>
                    <span className="text-slate-400">Service:</span>
                    <p className="font-semibold text-slate-900">{selectedAppointmentDetail.bookedServiceName || 'General Examination'}</p>
                  </div>
                  <div>
                    <span className="text-slate-400">Status:</span>
                    <p className="font-bold text-[#28006d]">{selectedAppointmentDetail.status}</p>
                  </div>
                  <div>
                    <span className="text-slate-400">Date & Time:</span>
                    <p className="font-semibold text-slate-900">
                      {selectedAppointmentDetail.appointmentDate} @ {selectedAppointmentDetail.startTime}
                    </p>
                  </div>
                  <div>
                    <span className="text-slate-400">Fee:</span>
                    <p className="font-bold text-emerald-700">
                      ${selectedAppointmentDetail.bookedPrice?.toFixed(2) || '85.00'} {selectedAppointmentDetail.bookedCurrency || 'USD'}
                    </p>
                  </div>
                </div>
              </div>
            </div>

            <div className="flex items-center justify-end pt-3 border-t">
              <button
                type="button"
                onClick={() => setSelectedAppointmentDetail(null)}
                className="px-4 py-2 font-semibold text-slate-700 bg-slate-100 hover:bg-slate-200 rounded-lg text-xs"
              >
                Close
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Register Pet Modal */}
      {isRegisterOpen && (
        <div className="fixed inset-0 z-[1000] flex items-center justify-center bg-black/60 backdrop-blur-sm p-4 overflow-y-auto">
          <div className="bg-white rounded-2xl max-w-lg w-full p-6 shadow-2xl space-y-4 animate-in fade-in zoom-in-95 max-h-[90vh] overflow-y-auto">
            <div className="flex items-center justify-between border-b pb-3">
              <div>
                <h3 className="text-lg font-bold text-slate-900 flex items-center gap-2">
                  <PawPrint className="size-5 text-[#28006d]" />
                  Register Companion Animal
                </h3>
                <p className="text-xs text-slate-500">Add pet record to CareID Health Vault</p>
              </div>
              <button
                type="button"
                onClick={() => setIsRegisterOpen(false)}
                className="p-1 text-slate-400 hover:text-slate-600 rounded-lg hover:bg-slate-100"
              >
                <X className="size-5" />
              </button>
            </div>

            {modalError && (
              <div className="p-3 bg-rose-50 border border-rose-200 text-rose-700 text-xs rounded-lg flex items-center gap-2">
                <AlertTriangle className="size-4 shrink-0" />
                <span>{modalError}</span>
              </div>
            )}

            <form onSubmit={handleRegisterPet} className="space-y-3 text-xs">
              <div>
                <label className="font-semibold text-slate-700">Pet Name *</label>
                <input
                  type="text"
                  required
                  placeholder="e.g. Luna, Milo, Bella"
                  value={newPet.name}
                  onChange={(e) => setNewPet({ ...newPet, name: e.target.value })}
                  className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2 focus:ring-2 focus:ring-[#28006d]"
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="font-semibold text-slate-700">Species *</label>
                  <select
                    value={newPet.species}
                    onChange={(e) => setNewPet({ ...newPet, species: e.target.value })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2 bg-white"
                  >
                    {speciesList.map((s) => (
                      <option key={s.id} value={s.name}>
                        {s.label}
                      </option>
                    ))}
                  </select>
                </div>

                <div>
                  <label className="font-semibold text-slate-700">Breed</label>
                  <input
                    type="text"
                    placeholder="e.g. Labrador Retriever"
                    value={newPet.breed || ''}
                    onChange={(e) => setNewPet({ ...newPet, breed: e.target.value })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                  />
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="font-semibold text-slate-700">Gender</label>
                  <select
                    value={newPet.gender || 'MALE'}
                    onChange={(e) => setNewPet({ ...newPet, gender: e.target.value })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2 bg-white"
                  >
                    <option value="MALE">Male</option>
                    <option value="FEMALE">Female</option>
                    <option value="NEUTERED_MALE">Neutered Male</option>
                    <option value="SPAYED_FEMALE">Spayed Female</option>
                  </select>
                </div>

                <div>
                  <label className="font-semibold text-slate-700">Approx. Age (Years)</label>
                  <input
                    type="number"
                    min="0"
                    max="40"
                    placeholder="e.g. 3"
                    value={newPet.age || ''}
                    onChange={(e) => setNewPet({ ...newPet, age: e.target.value ? Number(e.target.value) : undefined })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                  />
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="font-semibold text-slate-700">Weight (kg)</label>
                  <input
                    type="number"
                    step="0.1"
                    placeholder="e.g. 14.5"
                    value={newPet.weight || ''}
                    onChange={(e) => setNewPet({ ...newPet, weight: e.target.value ? Number(e.target.value) : undefined })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                  />
                </div>

                <div>
                  <label className="font-semibold text-slate-700">Microchip ID (15-digit ISO)</label>
                  <input
                    type="text"
                    placeholder="e.g. 985141002341592"
                    value={newPet.microchipId || ''}
                    onChange={(e) => setNewPet({ ...newPet, microchipId: e.target.value })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                  />
                </div>
              </div>

              <div>
                <label className="font-semibold text-slate-700">Owner User ID / Patient UUID *</label>
                <input
                  type="text"
                  required
                  placeholder="UUID of registered owner / patient account"
                  value={newPet.ownerUserId}
                  onChange={(e) => setNewPet({ ...newPet, ownerUserId: e.target.value })}
                  className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2 font-mono"
                />
              </div>

              <div>
                <label className="font-semibold text-slate-700">Clinical / Dietary Notes</label>
                <textarea
                  rows={2}
                  placeholder="Allergies, chronic conditions, behavioral notes..."
                  value={newPet.notes || ''}
                  onChange={(e) => setNewPet({ ...newPet, notes: e.target.value })}
                  className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                />
              </div>

              <div className="flex items-center justify-end gap-3 pt-3 border-t">
                <button
                  type="button"
                  onClick={() => setIsRegisterOpen(false)}
                  className="px-4 py-2 font-semibold text-slate-600 hover:bg-slate-100 rounded-lg"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={isSubmitting}
                  className="px-5 py-2 font-semibold text-white bg-[#28006d] hover:bg-[#3f1d8b] disabled:opacity-50 rounded-lg flex items-center gap-1.5"
                >
                  {isSubmitting ? <Loader2 className="size-4 animate-spin" /> : <Check className="size-4" />}
                  Register Companion
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Vaccinations Modal */}
      {isVaccinationsOpen && selectedPet && (
        <div className="fixed inset-0 z-[1000] flex items-center justify-center bg-black/60 backdrop-blur-sm p-4 overflow-y-auto">
          <div className="bg-white rounded-2xl max-w-2xl w-full p-6 shadow-2xl space-y-4 animate-in fade-in zoom-in-95 max-h-[90vh] overflow-y-auto">
            <div className="flex items-center justify-between border-b pb-3">
              <div>
                <h3 className="text-lg font-bold text-slate-900 flex items-center gap-2">
                  <Syringe className="size-5 text-emerald-600" />
                  Immunization Dossier — {selectedPet.name}
                </h3>
                <p className="text-xs text-slate-500">
                  {selectedPet.species} • Microchip: {selectedPet.microchipId || 'None'}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setIsVaccinationsOpen(false)}
                className="p-1 text-slate-400 hover:text-slate-600 rounded-lg hover:bg-slate-100"
              >
                <X className="size-5" />
              </button>
            </div>

            {/* Existing records */}
            <div className="space-y-2">
              <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700">Vaccination History</h4>
              {vaccinations.length === 0 ? (
                <div className="p-4 bg-slate-50 rounded-lg text-center text-xs text-slate-500 italic">
                  No immunization records documented for this companion animal.
                </div>
              ) : (
                <div className="space-y-2 max-h-48 overflow-y-auto">
                  {vaccinations.map((vac) => (
                    <div
                      key={vac.id}
                      className="p-3 bg-slate-50 border border-slate-200 rounded-lg flex items-center justify-between text-xs"
                    >
                      <div>
                        <p className="font-semibold text-slate-900">{vac.vaccineName}</p>
                        <p className="text-[11px] text-slate-500">
                          Administered: {vac.administeredDate}
                          {vac.dueDate ? ` • Due: ${vac.dueDate}` : ''}
                          {vac.veterinarian ? ` • Dr. ${vac.veterinarian}` : ''}
                        </p>
                      </div>
                      <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-emerald-100 text-emerald-800">
                        {vac.batchNumber ? `Batch #${vac.batchNumber}` : 'Verified'}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </div>

            {/* Add vaccination form */}
            <form onSubmit={handleAddVaccination} className="space-y-3 text-xs pt-3 border-t">
              <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700">Record New Vaccination</h4>
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="font-semibold text-slate-700">Vaccine Name *</label>
                  <input
                    type="text"
                    required
                    placeholder="e.g. Rabies 3-Year, DHPP Booster"
                    value={newVac.vaccineName}
                    onChange={(e) => setNewVac({ ...newVac, vaccineName: e.target.value })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                  />
                </div>
                <div>
                  <label className="font-semibold text-slate-700">Date Administered *</label>
                  <input
                    type="date"
                    required
                    value={newVac.administeredDate}
                    onChange={(e) => setNewVac({ ...newVac, administeredDate: e.target.value })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                  />
                </div>
              </div>

              <div className="grid grid-cols-3 gap-3">
                <div>
                  <label className="font-semibold text-slate-700">Next Due Date</label>
                  <input
                    type="date"
                    value={newVac.dueDate || ''}
                    onChange={(e) => setNewVac({ ...newVac, dueDate: e.target.value })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                  />
                </div>
                <div>
                  <label className="font-semibold text-slate-700">Batch / Serial #</label>
                  <input
                    type="text"
                    placeholder="e.g. RB-9921"
                    value={newVac.batchNumber || ''}
                    onChange={(e) => setNewVac({ ...newVac, batchNumber: e.target.value })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                  />
                </div>
                <div>
                  <label className="font-semibold text-slate-700">Veterinarian</label>
                  <input
                    type="text"
                    placeholder="Dr. Specialist"
                    value={newVac.veterinarian || ''}
                    onChange={(e) => setNewVac({ ...newVac, veterinarian: e.target.value })}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                  />
                </div>
              </div>

              <div className="flex items-center justify-end gap-3 pt-2">
                <button
                  type="button"
                  onClick={() => setIsVaccinationsOpen(false)}
                  className="px-4 py-2 font-semibold text-slate-600 hover:bg-slate-100 rounded-lg"
                >
                  Close
                </button>
                <button
                  type="submit"
                  disabled={isSubmitting}
                  className="px-5 py-2 font-semibold text-white bg-emerald-600 hover:bg-emerald-700 disabled:opacity-50 rounded-lg flex items-center gap-1.5"
                >
                  {isSubmitting ? <Loader2 className="size-4 animate-spin" /> : <Plus className="size-4" />}
                  Save Immunization
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Species Management Modal */}
      {isSpeciesModalOpen && (
        <div className="fixed inset-0 z-[1000] flex items-center justify-center bg-black/60 backdrop-blur-sm p-4 overflow-y-auto">
          <div className="bg-white rounded-2xl max-w-lg w-full p-6 shadow-2xl space-y-4 animate-in fade-in zoom-in-95 max-h-[90vh] overflow-y-auto">
            <div className="flex items-center justify-between border-b pb-3">
              <div>
                <h3 className="text-lg font-bold text-slate-900 flex items-center gap-2">
                  <Tag className="size-5 text-[#28006d]" />
                  Companion Species Management
                </h3>
                <p className="text-xs text-slate-500">Configure global veterinary species taxonomy</p>
              </div>
              <button
                type="button"
                onClick={() => setIsSpeciesModalOpen(false)}
                className="p-1 text-slate-400 hover:text-slate-600 rounded-lg hover:bg-slate-100"
              >
                <X className="size-5" />
              </button>
            </div>

            {speciesError && (
              <div className="p-3 bg-rose-50 border border-rose-200 text-rose-700 text-xs rounded-lg flex items-center gap-2">
                <AlertTriangle className="size-4 shrink-0" />
                <span>{speciesError}</span>
              </div>
            )}

            {/* List all species with toggle */}
            <div className="space-y-2">
              <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700">Existing Species</h4>
              <div className="space-y-1.5 max-h-52 overflow-y-auto">
                {allSpecies.map((s) => (
                  <div
                    key={s.id}
                    className="p-2.5 bg-slate-50 border border-slate-200 rounded-lg flex items-center justify-between text-xs"
                  >
                    <div>
                      <span className="font-bold text-slate-900">{s.label}</span>
                      <span className="ml-2 font-mono text-[11px] text-slate-500">({s.name})</span>
                    </div>
                    <button
                      type="button"
                      onClick={() => handleToggleSpecies(s.id, s.label)}
                      className={`px-2.5 py-1 rounded-full text-[10px] font-bold border transition-colors ${
                        s.isActive
                          ? 'bg-emerald-50 text-emerald-700 border-emerald-200 hover:bg-emerald-100'
                          : 'bg-slate-100 text-slate-500 border-slate-300 hover:bg-slate-200'
                      }`}
                    >
                      {s.isActive ? 'Active' : 'Disabled'}
                    </button>
                  </div>
                ))}
              </div>
            </div>

            {/* Add new species */}
            <form onSubmit={handleAddSpecies} className="space-y-3 text-xs pt-3 border-t">
              <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700">Add New Species</h4>
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="font-semibold text-slate-700">Species Code *</label>
                  <input
                    type="text"
                    required
                    placeholder="e.g. RABBIT, EQUINE"
                    value={newSpeciesName}
                    onChange={(e) => setNewSpeciesName(e.target.value)}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2 font-mono uppercase"
                  />
                </div>
                <div>
                  <label className="font-semibold text-slate-700">Display Label *</label>
                  <input
                    type="text"
                    required
                    placeholder="e.g. Rabbit, Horse"
                    value={newSpeciesLabel}
                    onChange={(e) => setNewSpeciesLabel(e.target.value)}
                    className="w-full mt-1 border border-slate-300 rounded-lg px-3 py-2"
                  />
                </div>
              </div>

              <div className="flex items-center justify-end gap-3 pt-2">
                <button
                  type="button"
                  onClick={() => setIsSpeciesModalOpen(false)}
                  className="px-4 py-2 font-semibold text-slate-600 hover:bg-slate-100 rounded-lg"
                >
                  Close
                </button>
                <button
                  type="submit"
                  disabled={speciesSubmitting}
                  className="px-5 py-2 font-semibold text-white bg-[#28006d] hover:bg-[#3f1d8b] disabled:opacity-50 rounded-lg flex items-center gap-1.5"
                >
                  {speciesSubmitting ? <Loader2 className="size-4 animate-spin" /> : <Plus className="size-4" />}
                  Add Species
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Global Notification Toast */}
      {toastMessage && (
        <div className="fixed bottom-6 right-6 z-[1100] bg-slate-900 text-white px-4 py-3 rounded-xl shadow-xl text-xs flex items-center gap-2 animate-in fade-in slide-in-from-bottom-5">
          <Check className="size-4 text-emerald-400" />
          <span>{toastMessage}</span>
        </div>
      )}
    </div>
  );
};

export default AdminPetDirectory;
