import React, { useState, useEffect, useRef } from 'react';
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
import './AdminPetDirectory.css';

import AdminSidebar from '../common/AdminSidebar';
import AdminProfileAvatar from '../common/AdminProfileAvatar';
import { formatDoctorTitle } from '../../utils/doctorFormatting';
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

  const petSearchSeqRef = useRef(0);
  const isFirstSearchEffectRef = useRef(true);

  const loadPets = async (overrideSearch?: string) => {
    const seq = ++petSearchSeqRef.current;
    const queryValue = overrideSearch !== undefined ? overrideSearch : search;
    setLoading(true);
    try {
      const res = await petService.listPets({
        search: queryValue.trim() || undefined,
        species: speciesFilter !== 'ALL' ? speciesFilter : undefined,
        page: 1,
        limit: 100,
      });
      if (seq === petSearchSeqRef.current) {
        setPets(res.data || []);
      }
    } catch (err: any) {
      if (seq === petSearchSeqRef.current) {
        console.error('Failed to load pets:', err);
      }
    } finally {
      if (seq === petSearchSeqRef.current) {
        setLoading(false);
      }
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

  // Search-as-you-type with 300ms debounce (preserving Enter submit)
  useEffect(() => {
    if (isFirstSearchEffectRef.current) {
      isFirstSearchEffectRef.current = false;
      return;
    }
    const timer = setTimeout(() => {
      loadPets(search);
    }, 300);
    return () => clearTimeout(timer);
  }, [search]);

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
    loadPets(search);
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
        <header className="careid-top-navbar pet-vault-top-navbar">
          <div className="careid-header-left">
            <button
              type="button"
              className="pet-vault-menu-btn"
              onClick={() => setIsDrawerOpen(true)}
              aria-label="Toggle Navigation Drawer"
            >
              <Menu size={20} />
            </button>
            <div className="pet-vault-breadcrumb">
              <span>{t('dashboard.nav.dashboard', 'Dashboard')}</span>
              <span>/</span>
              <span className="pet-vault-breadcrumb-current">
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
              aria-label="Refresh Data"
              className="pet-vault-refresh-btn"
            >
              <RefreshCw className="size-4" />
            </button>
            <AdminProfileAvatar />
          </div>
        </header>

        {/* Content Body */}
        <main className="pet-vault-main">
          <div className="pet-vault-container">
          {/* Title & Primary Action */}
          <div className="pet-vault-header">
            <div className="pet-vault-title-group">
              <h1 className="pet-vault-title">
                <PawPrint className="size-6 pet-vault-title-icon" />
                <span>Companion Animal Health Vault & Veterinary Services</span>
              </h1>
              <p className="pet-vault-subtitle">
                Unified Pet Records, Veterinary Consultations, and Cross-Platform Immunization Management
              </p>
            </div>
            <div className="pet-vault-actions">
              <button
                type="button"
                onClick={() => {
                  setSpeciesError(null);
                  loadAllSpecies();
                  setIsSpeciesModalOpen(true);
                }}
                className="pet-vault-btn-secondary"
              >
                <Tag className="size-4 text-[#28006d]" />
                <span>Manage Species</span>
              </button>
              <button
                type="button"
                onClick={() => {
                  setModalError(null);
                  setIsRegisterOpen(true);
                }}
                className="pet-vault-btn-primary"
              >
                <Plus className="size-4" />
                <span>Register Companion</span>
              </button>
            </div>
          </div>

          {/* 5 KPI Cards */}
          <div className="pet-vault-kpi-grid">
            <div className="pet-vault-kpi-card">
              <span className="pet-vault-kpi-label">
                <PawPrint className="size-3.5 text-slate-400" />
                Total Registered
              </span>
              <p className="pet-vault-kpi-value">{totalPets}</p>
              <p className="pet-vault-kpi-meta">Active Companions</p>
            </div>
            <div className="pet-vault-kpi-card">
              <span className="pet-vault-kpi-label">Canines (Dogs)</span>
              <p className="pet-vault-kpi-value pet-vault-kpi-value--indigo">{totalDogs}</p>
              <p className="pet-vault-kpi-meta">Verified microchips</p>
            </div>
            <div className="pet-vault-kpi-card">
              <span className="pet-vault-kpi-label">Felines (Cats)</span>
              <p className="pet-vault-kpi-value pet-vault-kpi-value--purple">{totalCats}</p>
              <p className="pet-vault-kpi-meta">Verified microchips</p>
            </div>
            <div className="pet-vault-kpi-card">
              <span className="pet-vault-kpi-label">
                <Syringe className="size-3.5 text-emerald-500" />
                Vaccine Records
              </span>
              <p className="pet-vault-kpi-value pet-vault-kpi-value--emerald">{totalVaccinations}</p>
              <p className="pet-vault-kpi-meta pet-vault-kpi-meta--emerald">Administered &amp; tracked</p>
            </div>
            <div className="pet-vault-kpi-card pet-vault-kpi-card--highlight">
              <span className="pet-vault-kpi-label pet-vault-kpi-label--highlight">
                <Calendar className="size-3.5 text-[#28006d]" />
                Upcoming Vet Consults
              </span>
              <p className="pet-vault-kpi-value pet-vault-kpi-value--brand">{upcomingAppointmentsCount}</p>
              <p className="pet-vault-kpi-meta pet-vault-kpi-meta--brand">Active appointments</p>
            </div>
          </div>

          {/* Navigation Tabs */}
          <div className="pet-vault-tabs" role="tablist" aria-label="Pet Vault Sections">
            <button
              type="button"
              role="tab"
              aria-selected={activeTab === 'pets'}
              onClick={() => setActiveTab('pets')}
              className={`pet-vault-tab ${activeTab === 'pets' ? 'pet-vault-tab--active' : ''}`}
            >
              <PawPrint className="size-4" />
              <span>Companion Directory</span>
              <span className="pet-vault-tab-count">{pets.length}</span>
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={activeTab === 'appointments'}
              onClick={() => setActiveTab('appointments')}
              className={`pet-vault-tab ${activeTab === 'appointments' ? 'pet-vault-tab--active' : ''}`}
            >
              <Calendar className="size-4" />
              <span>Veterinary Appointments</span>
              <span className="pet-vault-tab-count">{appointments.length}</span>
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={activeTab === 'vaccines'}
              onClick={() => setActiveTab('vaccines')}
              className={`pet-vault-tab ${activeTab === 'vaccines' ? 'pet-vault-tab--active' : ''}`}
            >
              <Syringe className="size-4" />
              <span>Vaccination Records</span>
              <span className="pet-vault-tab-count pet-vault-tab-count--emerald">{totalVaccinations}</span>
            </button>
          </div>

          {/* TAB 1: COMPANION DIRECTORY */}
          {activeTab === 'pets' && (
            <div className="pet-vault-section">
              {/* Filter & Search Bar */}
              <div className="pet-vault-filter-bar">
                <form onSubmit={handleSearchSubmit} className="pet-vault-search-wrap">
                  <Search className="pet-vault-search-icon size-4" />
                  <input
                    type="text"
                    placeholder="Search by name, breed, or microchip ID..."
                    value={search}
                    onChange={(e) => setSearch(e.target.value)}
                    className="pet-vault-search-input"
                  />
                </form>

                <div className="pet-vault-filter-select-wrap">
                  <Filter className="size-4 text-slate-400 shrink-0" />
                  <select
                    value={speciesFilter}
                    onChange={(e) => setSpeciesFilter(e.target.value)}
                    aria-label="Filter by species"
                    className="pet-vault-select"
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
              <div className="pet-vault-table-card">
                {loading ? (
                  <div className="pet-vault-state-box text-slate-400">
                    <Loader2 className="size-6 animate-spin text-[#28006d]" />
                    <span className="text-xs">Loading companion animal registry...</span>
                  </div>
                ) : pets.length === 0 ? (
                  <div className="pet-vault-state-box">
                    <PawPrint className="size-10 text-slate-300" />
                    <h3 className="text-sm font-semibold text-slate-700">No companion animals found</h3>
                    <p className="text-xs text-slate-500 max-w-sm">
                      No pets match the current search or filter criteria. Register a new pet using the button above.
                    </p>
                  </div>
                ) : (
                  <div className="pet-vault-table-scroll">
                    <table className="pet-vault-table">
                      <thead>
                        <tr>
                          <th>Companion Animal</th>
                          <th>Guardian / Owner ID</th>
                          <th>Microchip ID</th>
                          <th>Age / Gender</th>
                          <th>Weight</th>
                          <th>Vaccinations</th>
                          <th>Vet Appointments</th>
                          <th className="pet-vault-th-right">Actions</th>
                        </tr>
                      </thead>
                      <tbody>
                        {pets.map((pet) => {
                          const petAppts = appointments.filter((a) => a.petId === pet.id);
                          return (
                            <tr key={pet.id}>
                              <td>
                                <div className="pet-vault-entity-cell">
                                  <div className="pet-vault-avatar">
                                    <PawPrint className="size-4" />
                                  </div>
                                  <div>
                                    <p className="pet-vault-entity-name">{pet.name}</p>
                                    <p className="pet-vault-entity-sub">
                                      {pet.species} {pet.breed ? `• ${pet.breed}` : ''}
                                    </p>
                                  </div>
                                </div>
                              </td>
                              <td className="font-mono text-[12px] text-slate-600 whitespace-nowrap">
                                <div className="inline-flex items-center gap-1.5">
                                  <User className="size-3.5 text-slate-400 shrink-0" />
                                  <span>{pet.ownerUserId ? `${pet.ownerUserId.slice(0, 12)}...` : '—'}</span>
                                </div>
                              </td>
                              <td>
                                {pet.microchipId ? (
                                  <span className="pet-vault-mono-pill">
                                    {pet.microchipId}
                                  </span>
                                ) : (
                                  <span className="text-slate-400 italic text-xs">Not chipped</span>
                                )}
                              </td>
                              <td className="whitespace-nowrap">
                                {pet.age ? `${pet.age} yrs` : 'Unknown'} • {pet.gender || 'Unknown'}
                              </td>
                              <td className="whitespace-nowrap">
                                {pet.weight ? `${pet.weight} kg` : '—'}
                              </td>
                              <td>
                                <button
                                  type="button"
                                  onClick={() => handleOpenVaccinations(pet)}
                                  className="pet-vault-pill-btn pet-vault-pill-btn--emerald"
                                >
                                  <Syringe className="size-3" />
                                  <span>{pet.vaccinations?.length || 0} Records</span>
                                </button>
                              </td>
                              <td>
                                <button
                                  type="button"
                                  onClick={() => {
                                    setSelectedPetDetail(pet);
                                  }}
                                  className={`pet-vault-pill-btn ${
                                    petAppts.length > 0
                                      ? 'pet-vault-pill-btn--purple'
                                      : 'pet-vault-pill-btn--muted'
                                  }`}
                                >
                                  <Calendar className="size-3" />
                                  <span>{petAppts.length} Booked</span>
                                </button>
                              </td>
                              <td className="pet-vault-td-right">
                                <div className="pet-vault-row-actions">
                                  <button
                                    type="button"
                                    onClick={() => setSelectedPetDetail(pet)}
                                    title="View Pet Dossier"
                                    aria-label={`View ${pet.name}`}
                                    className="pet-vault-icon-btn pet-vault-icon-btn--view"
                                  >
                                    <Eye className="size-4" />
                                  </button>
                                  <button
                                    type="button"
                                    onClick={() => handleOpenVaccinations(pet)}
                                    title="Manage Vaccinations"
                                    aria-label={`Manage vaccinations for ${pet.name}`}
                                    className="pet-vault-icon-btn pet-vault-icon-btn--edit"
                                  >
                                    <Syringe className="size-4" />
                                  </button>
                                  <button
                                    type="button"
                                    onClick={() => handleDeletePet(pet.id, pet.name)}
                                    title="Delete Record"
                                    aria-label={`Delete ${pet.name}`}
                                    className="pet-vault-icon-btn pet-vault-icon-btn--delete"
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
            <div className="pet-vault-section">
              {/* Filter & Search Bar */}
              <div className="pet-vault-filter-bar">
                <div className="pet-vault-search-wrap">
                  <Search className="pet-vault-search-icon size-4" />
                  <input
                    type="text"
                    placeholder="Search by reference, pet, client, or veterinarian..."
                    value={appointmentSearch}
                    onChange={(e) => setAppointmentSearch(e.target.value)}
                    className="pet-vault-search-input"
                  />
                </div>

                <div className="pet-vault-filter-select-wrap">
                  <Filter className="size-4 text-slate-400 shrink-0" />
                  <select
                    value={appointmentStatusFilter}
                    onChange={(e) => setAppointmentStatusFilter(e.target.value)}
                    aria-label="Filter appointments by status"
                    className="pet-vault-select"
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
              <div className="pet-vault-table-card">
                {loadingAppointments ? (
                  <div className="pet-vault-state-box text-slate-400">
                    <Loader2 className="size-6 animate-spin text-[#28006d]" />
                    <span className="text-xs">Loading veterinary consultations...</span>
                  </div>
                ) : filteredAppointments.length === 0 ? (
                  <div className="pet-vault-state-box">
                    <Calendar className="size-10 text-slate-300" />
                    <h3 className="text-sm font-semibold text-slate-700">No veterinary appointments found</h3>
                    <p className="text-xs text-slate-500 max-w-sm">
                      Appointments booked by patients through the CareID Veterinary network will appear here in real time.
                    </p>
                  </div>
                ) : (
                  <div className="pet-vault-table-scroll">
                    <table className="pet-vault-table">
                      <thead>
                        <tr>
                          <th>Reference / ID</th>
                          <th>Companion Animal</th>
                          <th>Guardian / Owner</th>
                          <th>Veterinarian</th>
                          <th>Consultation Service</th>
                          <th>Schedule</th>
                          <th>Status</th>
                          <th className="pet-vault-th-right">Action</th>
                        </tr>
                      </thead>
                      <tbody>
                        {filteredAppointments.map((apt) => {
                          const statusColors: Record<string, string> = {
                            SCHEDULED: 'bg-blue-50 text-blue-700 border-blue-200',
                            CONFIRMED: 'bg-purple-50 text-[#28006d] border-purple-200',
                            COMPLETED: 'bg-emerald-50 text-emerald-700 border-emerald-200',
                            CANCELLED: 'bg-rose-50 text-rose-700 border-rose-200',
                          };
                          const badgeClass = statusColors[apt.status] || 'bg-slate-100 text-slate-700 border-slate-200';

                          return (
                            <tr key={apt.id}>
                              <td className="font-mono font-medium text-slate-900 whitespace-nowrap">
                                <div>
                                  <p className="text-[#28006d] font-bold">{apt.appointmentNumber || `#${apt.id.slice(0, 8)}`}</p>
                                  <p className="text-[11px] text-slate-400">{apt.type}</p>
                                </div>
                              </td>
                              <td>
                                <div className="pet-vault-entity-cell">
                                  <div className="pet-vault-avatar">
                                    <PawPrint className="size-3.5" />
                                  </div>
                                  <div>
                                    <p className="pet-vault-entity-name">{apt.pet?.name || 'Companion Animal'}</p>
                                    <p className="pet-vault-entity-sub">
                                      {apt.pet?.species || 'Pet'} {apt.pet?.breed ? `• ${apt.pet.breed}` : ''}
                                    </p>
                                  </div>
                                </div>
                              </td>
                              <td>
                                <div>
                                  <p className="font-medium text-slate-900 whitespace-nowrap">
                                    {apt.patient ? `${apt.patient.firstName} ${apt.patient.lastName}` : 'CareID Patient'}
                                  </p>
                                  <p className="text-[11px] text-slate-500 font-mono whitespace-nowrap">
                                    {apt.patient?.mrn || (apt.patient?.phone ? apt.patient.phone : apt.patientProfileId.slice(0, 8))}
                                  </p>
                                </div>
                              </td>
                              <td>
                                <div className="flex items-center gap-2 whitespace-nowrap">
                                  <Stethoscope className="size-3.5 text-indigo-600 shrink-0" />
                                  <div>
                                    <p className="font-medium text-slate-900">
                                      {apt.doctor
                                        ? formatDoctorTitle(`${apt.doctor.firstName} ${apt.doctor.lastName}`)
                                        : 'Dr. Specialist, DVM'}
                                    </p>
                                    <p className="text-[11px] text-indigo-700 font-semibold">
                                      {apt.doctor?.specialization || 'Veterinary Medicine'}
                                    </p>
                                  </div>
                                </div>
                              </td>
                              <td>
                                <div>
                                  <p className="font-semibold text-slate-900">
                                    {apt.bookedServiceName || 'Veterinary Examination'}
                                  </p>
                                  <p className="text-[11px] font-bold text-emerald-700">
                                    {apt.bookedPrice ? `$${apt.bookedPrice.toFixed(2)} ${apt.bookedCurrency || 'USD'}` : 'Included'}
                                  </p>
                                </div>
                              </td>
                              <td className="whitespace-nowrap">
                                <div>
                                  <p className="font-medium text-slate-900 inline-flex items-center gap-1.5">
                                    <Calendar className="size-3 text-slate-400" />
                                    <span>{apt.appointmentDate}</span>
                                  </p>
                                  <p className="text-[11px] text-slate-500 flex items-center gap-1.5 mt-0.5">
                                    <Clock className="size-3 text-slate-400" />
                                    <span>{apt.startTime} ({apt.durationMinutes} min)</span>
                                  </p>
                                </div>
                              </td>
                              <td>
                                <span className={`inline-flex items-center px-2.5 py-0.5 rounded-full text-[10px] font-bold border uppercase tracking-wider whitespace-nowrap ${badgeClass}`}>
                                  {apt.status}
                                </span>
                              </td>
                              <td className="pet-vault-td-right">
                                <button
                                  type="button"
                                  onClick={() => setSelectedAppointmentDetail(apt)}
                                  className="pet-vault-details-btn"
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
            <div className="pet-vault-section">
              <div className="pet-vault-table-card">
                <div className="pet-vault-table-header-bar">
                  <div>
                    <h3 className="text-sm font-bold text-slate-900 flex items-center gap-2">
                      <Syringe className="size-4 text-emerald-600" />
                      All Documented Veterinary Vaccinations
                    </h3>
                    <p className="text-xs text-slate-500 mt-0.5">Comprehensive audit trail of administered companion inoculations</p>
                  </div>
                  <span className="pet-vault-pill-btn pet-vault-pill-btn--emerald">
                    {allVaccinationsList.length} Total Doses Administered
                  </span>
                </div>

                {allVaccinationsList.length === 0 ? (
                  <div className="pet-vault-state-box">
                    <Syringe className="size-10 text-slate-300" />
                    <h3 className="text-sm font-semibold text-slate-700">No vaccination records documented</h3>
                    <p className="text-xs text-slate-500 max-w-sm">
                      Use the &quot;Manage Vaccinations&quot; action on any pet in the Companion Directory to record immunizations.
                    </p>
                  </div>
                ) : (
                  <div className="pet-vault-table-scroll">
                    <table className="pet-vault-table">
                      <thead>
                        <tr>
                          <th>Companion Animal</th>
                          <th>Vaccine Name</th>
                          <th>Administered Date</th>
                          <th>Next Due Date</th>
                          <th>Batch / Serial #</th>
                          <th>Veterinarian / Clinic</th>
                          <th>Verification</th>
                        </tr>
                      </thead>
                      <tbody>
                        {allVaccinationsList.map((vac) => (
                          <tr key={vac.id}>
                            <td>
                              <div className="pet-vault-entity-cell">
                                <PawPrint className="size-4 text-[#28006d] shrink-0" />
                                <div>
                                  <p className="pet-vault-entity-name">{vac.petName}</p>
                                  <p className="pet-vault-entity-sub">{vac.petSpecies} {vac.petBreed ? `• ${vac.petBreed}` : ''}</p>
                                </div>
                              </div>
                            </td>
                            <td className="font-bold text-slate-900">
                              {vac.vaccineName}
                            </td>
                            <td className="whitespace-nowrap">
                              {vac.administeredDate}
                            </td>
                            <td className="whitespace-nowrap">
                              {vac.dueDate ? (
                                <span className="font-semibold text-indigo-700">{vac.dueDate}</span>
                              ) : (
                                <span className="text-slate-400">—</span>
                              )}
                            </td>
                            <td>
                              {vac.batchNumber ? (
                                <span className="pet-vault-mono-pill">
                                  {vac.batchNumber}
                                </span>
                              ) : (
                                '—'
                              )}
                            </td>
                            <td>
                              {vac.veterinarian ? formatDoctorTitle(vac.veterinarian) : (vac.clinicName || 'CareID Health Vault')}
                            </td>
                            <td>
                              <span className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-bold bg-emerald-100 text-emerald-800 whitespace-nowrap">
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
          </div>
        </main>
      </div>

      {/* Pet Detail Modal Drawer */}
      {selectedPetDetail && (
        <div className="pet-vault-modal-backdrop" role="dialog" aria-modal="true">
          <div className="pet-vault-modal pet-vault-modal--wide">
            <div className="pet-vault-modal-header">
              <div className="flex items-center gap-3">
                <div className="size-11 rounded-full bg-purple-50 text-[#28006d] flex items-center justify-center font-bold text-lg border border-purple-200 shrink-0">
                  <PawPrint className="size-5" />
                </div>
                <div>
                  <h3 className="pet-vault-modal-title">
                    <span>{selectedPetDetail.name}</span>
                    <span className="pet-vault-pill-btn pet-vault-pill-btn--purple">
                      {selectedPetDetail.species}
                    </span>
                  </h3>
                  <p className="pet-vault-modal-subtitle">
                    Microchip: <span className="font-mono font-semibold">{selectedPetDetail.microchipId || 'Not registered'}</span> • CareID Companion Record
                  </p>
                </div>
              </div>
              <button
                type="button"
                onClick={() => setSelectedPetDetail(null)}
                aria-label="Close modal"
                className="pet-vault-modal-close"
              >
                <X className="size-5" />
              </button>
            </div>

            <div className="pet-vault-modal-body">
              {/* Quick Profile Grid */}
              <div className="pet-vault-summary-grid-4 text-xs">
                <div>
                  <span className="text-slate-400 font-medium">Breed</span>
                  <p className="font-semibold text-slate-900 mt-1">{selectedPetDetail.breed || 'Standard'}</p>
                </div>
                <div>
                  <span className="text-slate-400 font-medium">Age & Gender</span>
                  <p className="font-semibold text-slate-900 mt-1">
                    {selectedPetDetail.age ? `${selectedPetDetail.age} yrs` : 'Unknown'} • {selectedPetDetail.gender || 'Unknown'}
                  </p>
                </div>
                <div>
                  <span className="text-slate-400 font-medium">Weight</span>
                  <p className="font-semibold text-slate-900 mt-1">
                    {selectedPetDetail.weight ? `${selectedPetDetail.weight} kg` : '—'}
                  </p>
                </div>
                <div>
                  <span className="text-slate-400 font-medium">Owner Account</span>
                  <p className="font-mono text-[11px] font-semibold text-[#28006d] mt-1 truncate" title={selectedPetDetail.ownerUserId}>
                    {selectedPetDetail.ownerUserId.slice(0, 12)}...
                  </p>
                </div>
              </div>

              {/* Associated Veterinary Consultations */}
              <div className="flex flex-col gap-2">
                <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700 flex items-center gap-1.5">
                  <Calendar className="size-3.5 text-[#28006d]" />
                  Veterinary Consultations History
                </h4>
                {appointments.filter((a) => a.petId === selectedPetDetail.id).length === 0 ? (
                  <div className="pet-vault-info-card text-center text-xs text-slate-500 italic">
                    No consultation appointments booked for {selectedPetDetail.name} yet.
                  </div>
                ) : (
                  <div className="flex flex-col gap-2 max-h-48 overflow-y-auto">
                    {appointments
                      .filter((a) => a.petId === selectedPetDetail.id)
                      .map((apt) => (
                        <div
                          key={apt.id}
                          className="pet-vault-list-row text-xs"
                        >
                          <div>
                            <p className="font-semibold text-slate-900">
                              {apt.bookedServiceName || 'Veterinary Consultation'}
                            </p>
                            <p className="text-[11px] text-slate-500">
                              {apt.appointmentDate} @ {apt.startTime} ({apt.durationMinutes} min) •{' '}
                              {apt.doctor ? formatDoctorTitle(`${apt.doctor.firstName} ${apt.doctor.lastName}`) : 'Dr. Specialist'}
                            </p>
                          </div>
                          <div className="text-right shrink-0">
                            <span className="pet-vault-pill-btn pet-vault-pill-btn--purple">
                              {apt.status}
                            </span>
                            <p className="text-[10px] font-mono text-slate-400 mt-1">{apt.appointmentNumber}</p>
                          </div>
                        </div>
                      ))}
                  </div>
                )}
              </div>

              {/* Immunization History */}
              <div className="flex flex-col gap-2">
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
                    className="text-xs font-bold text-emerald-700 hover:underline"
                  >
                    + Add Vaccine
                  </button>
                </div>
                {(!selectedPetDetail.vaccinations || selectedPetDetail.vaccinations.length === 0) ? (
                  <div className="pet-vault-info-card text-center text-xs text-slate-500 italic">
                    No immunizations recorded.
                  </div>
                ) : (
                  <div className="flex flex-col gap-2 max-h-40 overflow-y-auto">
                    {selectedPetDetail.vaccinations.map((vac) => (
                      <div
                        key={vac.id}
                        className="pet-vault-list-row text-xs"
                      >
                        <div>
                          <p className="font-semibold text-slate-900">{vac.vaccineName}</p>
                          <p className="text-[11px] text-slate-500">
                            Date: {vac.administeredDate} {vac.dueDate ? `• Next Due: ${vac.dueDate}` : ''}
                          </p>
                        </div>
                        <span className="pet-vault-mono-pill">
                          {vac.batchNumber ? `Batch: ${vac.batchNumber}` : 'Verified'}
                        </span>
                      </div>
                    ))}
                  </div>
                )}
              </div>
            </div>

            <div className="pet-vault-modal-footer">
              <button
                type="button"
                onClick={() => setSelectedPetDetail(null)}
                className="pet-vault-btn-secondary"
              >
                Close Dossier
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Appointment Detail Modal */}
      {selectedAppointmentDetail && (
        <div className="pet-vault-modal-backdrop" role="dialog" aria-modal="true">
          <div className="pet-vault-modal">
            <div className="pet-vault-modal-header">
              <div>
                <h3 className="pet-vault-modal-title">
                  <Calendar className="size-5 text-[#28006d]" />
                  Veterinary Appointment Dossier
                </h3>
                <p className="pet-vault-modal-subtitle font-mono">
                  {selectedAppointmentDetail.appointmentNumber || selectedAppointmentDetail.id}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setSelectedAppointmentDetail(null)}
                aria-label="Close modal"
                className="pet-vault-modal-close"
              >
                <X className="size-5" />
              </button>
            </div>

            <div className="pet-vault-modal-body text-xs">
              {/* Pet Info */}
              <div className="pet-vault-info-card pet-vault-info-card--purple">
                <span className="text-[10px] font-bold uppercase tracking-wider text-[#28006d]">
                  Companion Animal Patient
                </span>
                <div className="flex items-center gap-3">
                  <div className="size-8 rounded-full bg-[#28006d] text-white flex items-center justify-center font-bold shrink-0">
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
              <div className="pet-vault-info-card">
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
              <div className="pet-vault-info-card pet-vault-info-card--indigo">
                <span className="text-[10px] font-bold uppercase tracking-wider text-indigo-700">
                  Attending Veterinarian
                </span>
                <p className="font-bold text-slate-900">
                  {selectedAppointmentDetail.doctor
                    ? formatDoctorTitle(`${selectedAppointmentDetail.doctor.firstName} ${selectedAppointmentDetail.doctor.lastName}`)
                    : 'Dr. Emily Thorne, DVM'}
                </p>
                <p className="text-indigo-800 font-semibold text-[11px]">
                  Specialty: {selectedAppointmentDetail.doctor?.specialization || 'Veterinary Medicine'} • Reg: {selectedAppointmentDetail.doctor?.registrationNumber || 'VET-REG-606707'}
                </p>
              </div>

              {/* Consultation Details */}
              <div className="pet-vault-info-card">
                <span className="text-[10px] font-bold uppercase tracking-wider text-slate-500">
                  Consultation Scope & Schedule
                </span>
                <div className="pet-vault-form-grid-2 text-slate-700">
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

            <div className="pet-vault-modal-footer">
              <button
                type="button"
                onClick={() => setSelectedAppointmentDetail(null)}
                className="pet-vault-btn-secondary"
              >
                Close
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Register Pet Modal */}
      {isRegisterOpen && (
        <div className="pet-vault-modal-backdrop" role="dialog" aria-modal="true">
          <div className="pet-vault-modal">
            <div className="pet-vault-modal-header">
              <div>
                <h3 className="pet-vault-modal-title">
                  <PawPrint className="size-5 text-[#28006d]" />
                  Register Companion Animal
                </h3>
                <p className="pet-vault-modal-subtitle">Add pet record to CareID Health Vault</p>
              </div>
              <button
                type="button"
                onClick={() => setIsRegisterOpen(false)}
                aria-label="Close modal"
                className="pet-vault-modal-close"
              >
                <X className="size-5" />
              </button>
            </div>

            <form onSubmit={handleRegisterPet} className="flex flex-col flex-1 min-h-0">
              <div className="pet-vault-modal-body text-xs">
                {modalError && (
                  <div className="pet-vault-info-card text-rose-700 bg-rose-50 border-rose-200 flex-row items-center gap-2">
                    <AlertTriangle className="size-4 shrink-0" />
                    <span>{modalError}</span>
                  </div>
                )}

                <div>
                  <label className="pet-vault-field-label">Pet Name *</label>
                  <input
                    type="text"
                    required
                    placeholder="e.g. Luna, Milo, Bella"
                    value={newPet.name}
                    onChange={(e) => setNewPet({ ...newPet, name: e.target.value })}
                    className="pet-vault-field-input"
                  />
                </div>

                <div className="pet-vault-form-grid-2">
                  <div>
                    <label className="pet-vault-field-label">Species *</label>
                    <select
                      value={newPet.species}
                      onChange={(e) => setNewPet({ ...newPet, species: e.target.value })}
                      className="pet-vault-field-input"
                    >
                      {speciesList.map((s) => (
                        <option key={s.id} value={s.name}>
                          {s.label}
                        </option>
                      ))}
                    </select>
                  </div>

                  <div>
                    <label className="pet-vault-field-label">Breed</label>
                    <input
                      type="text"
                      placeholder="e.g. Labrador Retriever"
                      value={newPet.breed || ''}
                      onChange={(e) => setNewPet({ ...newPet, breed: e.target.value })}
                      className="pet-vault-field-input"
                    />
                  </div>
                </div>

                <div className="pet-vault-form-grid-2">
                  <div>
                    <label className="pet-vault-field-label">Gender</label>
                    <select
                      value={newPet.gender || 'MALE'}
                      onChange={(e) => setNewPet({ ...newPet, gender: e.target.value })}
                      className="pet-vault-field-input"
                    >
                      <option value="MALE">Male</option>
                      <option value="FEMALE">Female</option>
                      <option value="NEUTERED_MALE">Neutered Male</option>
                      <option value="SPAYED_FEMALE">Spayed Female</option>
                    </select>
                  </div>

                  <div>
                    <label className="pet-vault-field-label">Approx. Age (Years)</label>
                    <input
                      type="number"
                      min="0"
                      max="40"
                      placeholder="e.g. 3"
                      value={newPet.age || ''}
                      onChange={(e) => setNewPet({ ...newPet, age: e.target.value ? Number(e.target.value) : undefined })}
                      className="pet-vault-field-input"
                    />
                  </div>
                </div>

                <div className="pet-vault-form-grid-2">
                  <div>
                    <label className="pet-vault-field-label">Weight (kg)</label>
                    <input
                      type="number"
                      step="0.1"
                      placeholder="e.g. 14.5"
                      value={newPet.weight || ''}
                      onChange={(e) => setNewPet({ ...newPet, weight: e.target.value ? Number(e.target.value) : undefined })}
                      className="pet-vault-field-input"
                    />
                  </div>

                  <div>
                    <label className="pet-vault-field-label">Microchip ID (15-digit ISO)</label>
                    <input
                      type="text"
                      placeholder="e.g. 985141002341592"
                      value={newPet.microchipId || ''}
                      onChange={(e) => setNewPet({ ...newPet, microchipId: e.target.value })}
                      className="pet-vault-field-input"
                    />
                  </div>
                </div>

                <div>
                  <label className="pet-vault-field-label">Owner User ID / Patient UUID *</label>
                  <input
                    type="text"
                    required
                    placeholder="UUID of registered owner / patient account"
                    value={newPet.ownerUserId}
                    onChange={(e) => setNewPet({ ...newPet, ownerUserId: e.target.value })}
                    className="pet-vault-field-input font-mono"
                  />
                </div>

                <div>
                  <label className="pet-vault-field-label">Clinical / Dietary Notes</label>
                  <textarea
                    rows={2}
                    placeholder="Allergies, chronic conditions, behavioral notes..."
                    value={newPet.notes || ''}
                    onChange={(e) => setNewPet({ ...newPet, notes: e.target.value })}
                    className="pet-vault-field-input"
                  />
                </div>
              </div>

              <div className="pet-vault-modal-footer">
                <button
                  type="button"
                  onClick={() => setIsRegisterOpen(false)}
                  className="pet-vault-btn-secondary"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={isSubmitting}
                  className="pet-vault-btn-primary disabled:opacity-50"
                >
                  {isSubmitting ? <Loader2 className="size-4 animate-spin" /> : <Check className="size-4" />}
                  <span>Register Companion</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Vaccinations Modal */}
      {isVaccinationsOpen && selectedPet && (
        <div className="pet-vault-modal-backdrop" role="dialog" aria-modal="true">
          <div className="pet-vault-modal pet-vault-modal--wide">
            <div className="pet-vault-modal-header">
              <div>
                <h3 className="pet-vault-modal-title">
                  <Syringe className="size-5 text-emerald-600" />
                  Immunization Dossier — {selectedPet.name}
                </h3>
                <p className="pet-vault-modal-subtitle">
                  {selectedPet.species} • Microchip: {selectedPet.microchipId || 'None'}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setIsVaccinationsOpen(false)}
                aria-label="Close modal"
                className="pet-vault-modal-close"
              >
                <X className="size-5" />
              </button>
            </div>

            <form onSubmit={handleAddVaccination} className="flex flex-col flex-1 min-h-0">
              <div className="pet-vault-modal-body text-xs">
                {/* Existing records */}
                <div className="flex flex-col gap-2">
                  <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700">Vaccination History</h4>
                  {vaccinations.length === 0 ? (
                    <div className="pet-vault-info-card text-center text-xs text-slate-500 italic">
                      No immunization records documented for this companion animal.
                    </div>
                  ) : (
                    <div className="flex flex-col gap-2 max-h-48 overflow-y-auto">
                      {vaccinations.map((vac) => (
                        <div
                          key={vac.id}
                          className="pet-vault-list-row text-xs"
                        >
                          <div>
                            <p className="font-semibold text-slate-900">{vac.vaccineName}</p>
                            <p className="text-[11px] text-slate-500">
                              Administered: {vac.administeredDate}
                              {vac.dueDate ? ` • Due: ${vac.dueDate}` : ''}
                              {vac.veterinarian ? ` • ${formatDoctorTitle(vac.veterinarian)}` : ''}
                            </p>
                          </div>
                          <span className="pet-vault-pill-btn pet-vault-pill-btn--emerald">
                            {vac.batchNumber ? `Batch #${vac.batchNumber}` : 'Verified'}
                          </span>
                        </div>
                      ))}
                    </div>
                  )}
                </div>

                {/* Add vaccination form */}
                <div className="flex flex-col gap-3 pt-3 border-t border-slate-200">
                  <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700">Record New Vaccination</h4>
                  <div className="pet-vault-form-grid-2">
                    <div>
                      <label className="pet-vault-field-label">Vaccine Name *</label>
                      <input
                        type="text"
                        required
                        placeholder="e.g. Rabies 3-Year, DHPP Booster"
                        value={newVac.vaccineName}
                        onChange={(e) => setNewVac({ ...newVac, vaccineName: e.target.value })}
                        className="pet-vault-field-input"
                      />
                    </div>
                    <div>
                      <label className="pet-vault-field-label">Date Administered *</label>
                      <input
                        type="date"
                        required
                        value={newVac.administeredDate}
                        onChange={(e) => setNewVac({ ...newVac, administeredDate: e.target.value })}
                        className="pet-vault-field-input"
                      />
                    </div>
                  </div>

                  <div className="pet-vault-form-grid-3">
                    <div>
                      <label className="pet-vault-field-label">Next Due Date</label>
                      <input
                        type="date"
                        value={newVac.dueDate || ''}
                        onChange={(e) => setNewVac({ ...newVac, dueDate: e.target.value })}
                        className="pet-vault-field-input"
                      />
                    </div>
                    <div>
                      <label className="pet-vault-field-label">Batch / Serial #</label>
                      <input
                        type="text"
                        placeholder="e.g. RB-9921"
                        value={newVac.batchNumber || ''}
                        onChange={(e) => setNewVac({ ...newVac, batchNumber: e.target.value })}
                        className="pet-vault-field-input"
                      />
                    </div>
                    <div>
                      <label className="pet-vault-field-label">Veterinarian</label>
                      <input
                        type="text"
                        placeholder="Dr. Specialist"
                        value={newVac.veterinarian || ''}
                        onChange={(e) => setNewVac({ ...newVac, veterinarian: e.target.value })}
                        className="pet-vault-field-input"
                      />
                    </div>
                  </div>
                </div>
              </div>

              <div className="pet-vault-modal-footer">
                <button
                  type="button"
                  onClick={() => setIsVaccinationsOpen(false)}
                  className="pet-vault-btn-secondary"
                >
                  Close
                </button>
                <button
                  type="submit"
                  disabled={isSubmitting}
                  className="pet-vault-btn-primary disabled:opacity-50"
                >
                  {isSubmitting ? <Loader2 className="size-4 animate-spin" /> : <Plus className="size-4" />}
                  <span>Save Immunization</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Species Management Modal */}
      {isSpeciesModalOpen && (
        <div className="pet-vault-modal-backdrop" role="dialog" aria-modal="true">
          <div className="pet-vault-modal">
            <div className="pet-vault-modal-header">
              <div>
                <h3 className="pet-vault-modal-title">
                  <Tag className="size-5 text-[#28006d]" />
                  Companion Species Management
                </h3>
                <p className="pet-vault-modal-subtitle">Configure global veterinary species taxonomy</p>
              </div>
              <button
                type="button"
                onClick={() => setIsSpeciesModalOpen(false)}
                aria-label="Close modal"
                className="pet-vault-modal-close"
              >
                <X className="size-5" />
              </button>
            </div>

            <form onSubmit={handleAddSpecies} className="flex flex-col flex-1 min-h-0">
              <div className="pet-vault-modal-body text-xs">
                {speciesError && (
                  <div className="pet-vault-info-card text-rose-700 bg-rose-50 border-rose-200 flex-row items-center gap-2">
                    <AlertTriangle className="size-4 shrink-0" />
                    <span>{speciesError}</span>
                  </div>
                )}

                {/* List all species with toggle */}
                <div className="flex flex-col gap-2">
                  <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700">Existing Species</h4>
                  <div className="flex flex-col gap-2 max-h-52 overflow-y-auto">
                    {allSpecies.map((s) => (
                      <div
                        key={s.id}
                        className="pet-vault-list-row text-xs"
                      >
                        <div>
                          <span className="font-bold text-slate-900">{s.label}</span>
                          <span className="ml-2 font-mono text-[11px] text-slate-500">({s.name})</span>
                        </div>
                        <button
                          type="button"
                          onClick={() => handleToggleSpecies(s.id, s.label)}
                          className={`pet-vault-pill-btn ${
                            s.isActive
                              ? 'pet-vault-pill-btn--emerald'
                              : 'pet-vault-pill-btn--muted'
                          }`}
                        >
                          {s.isActive ? 'Active' : 'Disabled'}
                        </button>
                      </div>
                    ))}
                  </div>
                </div>

                {/* Add new species */}
                <div className="flex flex-col gap-3 pt-3 border-t border-slate-200">
                  <h4 className="text-xs font-bold uppercase tracking-wider text-slate-700">Add New Species</h4>
                  <div className="pet-vault-form-grid-2">
                    <div>
                      <label className="pet-vault-field-label">Species Code *</label>
                      <input
                        type="text"
                        required
                        placeholder="e.g. RABBIT, EQUINE"
                        value={newSpeciesName}
                        onChange={(e) => setNewSpeciesName(e.target.value)}
                        className="pet-vault-field-input font-mono uppercase"
                      />
                    </div>
                    <div>
                      <label className="pet-vault-field-label">Display Label *</label>
                      <input
                        type="text"
                        required
                        placeholder="e.g. Rabbit, Horse"
                        value={newSpeciesLabel}
                        onChange={(e) => setNewSpeciesLabel(e.target.value)}
                        className="pet-vault-field-input"
                      />
                    </div>
                  </div>
                </div>
              </div>

              <div className="pet-vault-modal-footer">
                <button
                  type="button"
                  onClick={() => setIsSpeciesModalOpen(false)}
                  className="pet-vault-btn-secondary"
                >
                  Close
                </button>
                <button
                  type="submit"
                  disabled={speciesSubmitting}
                  className="pet-vault-btn-primary disabled:opacity-50"
                >
                  {speciesSubmitting ? <Loader2 className="size-4 animate-spin" /> : <Plus className="size-4" />}
                  <span>Add Species</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Global Notification Toast */}
      {toastMessage && (
        <div className="pet-vault-toast">
          <Check className="size-4 text-emerald-400" />
          <span>{toastMessage}</span>
        </div>
      )}
    </div>
  );
};

export default AdminPetDirectory;
