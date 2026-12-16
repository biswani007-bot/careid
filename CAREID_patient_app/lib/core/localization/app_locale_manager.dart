import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─── InheritedNotifier scope ──────────────────────────────────────────────────
// Wrap MaterialApp with AppLocaleScope once.
// Every widget that calls context.tr() automatically rebuilds when language
// changes — no ListenableBuilder per page needed.
class AppLocaleScope extends InheritedNotifier<AppLocaleManager> {
  const AppLocaleScope({
    super.key,
    required AppLocaleManager manager,
    required super.child,
  }) : super(notifier: manager);

  static AppLocaleManager of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<AppLocaleScope>();
    return scope?.notifier ?? AppLocaleManager.instance;
  }
}

// ─── Singleton ChangeNotifier ─────────────────────────────────────────────────
class AppLocaleManager extends ChangeNotifier {
  static final AppLocaleManager instance = AppLocaleManager._internal();
  AppLocaleManager._internal();

  static const String _prefKey = 'selected_language';
  String _currentLanguage = 'EN';

  String get currentLanguage => _currentLanguage;
  bool get isSpanish => _currentLanguage == 'ESP';

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved != null && (saved == 'EN' || saved == 'ESP')) {
        _currentLanguage = saved;
      }
    } catch (e) {
      debugPrint('[AppLocaleManager] Error initializing locale: $e');
    }
    notifyListeners();
  }

  Future<void> setLanguage(String lang) async {
    if (lang != 'EN' && lang != 'ESP') return;
    if (_currentLanguage == lang) return;
    _currentLanguage = lang;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, lang);
    } catch (e) {
      debugPrint('[AppLocaleManager] Error saving locale: $e');
    }
  }

  String translate(String key) {
    if (isSpanish) {
      return _spanishStrings[key] ?? _englishStrings[key] ?? key;
    }
    return _englishStrings[key] ?? key;
  }

  // ── English ────────────────────────────────────────────────────────────────
  static const Map<String, String> _englishStrings = {
    // Auth & Login
    'app_name': 'CareID Patient App',
    'app_tagline': 'Your health journey simplified',
    'welcome_back': 'Welcome Back',
    'login_subtitle': 'Secure access to your medical ecosystem.',
    'phone_number': 'Mobile Number',
    'enter_phone': 'Enter your mobile number',
    'send_otp': 'Send OTP',
    'sending_otp': 'Sending OTP...',
    'agree_terms': 'By continuing, you agree to our Terms of Service and Privacy Policy',
    'verify_phone': 'Verify Account',
    'enter_code': 'Enter the 6-digit code sent to',
    'verify_proceed': 'Verify & Proceed',
    'verifying': 'Verifying...',
    'didnt_receive': "Didn't receive the code? ",
    'resend_otp': 'Resend OTP',
    'resend_in': 'Resend in',
    'resend_code': 'Resend Code',
    'login_with_biometrics': 'Login with Biometrics',
    'create_account': 'Create Account',
    'dont_have_vault': "Don't have an account? ",
    'need_help': 'Need help?',
    'wait': 'Wait',

    // Navigation
    'nav_home': 'Home',
    'nav_records': 'Records',
    'nav_doctors': 'Doctor',
    'nav_insurance': 'Insurance',
    'nav_profile': 'Profile',

    // Home Screen
    'home_title': 'CareID',
    'digital_health_id': 'Digital Health ID',
    'add_to_wallet': 'Add to Wallet',
    'quick_actions': 'Quick Actions',
    'scan_qr': 'Scan QR',
    'upload_record': 'Upload Record',
    'insurance_card': 'Insurance Card',
    'emergency_contacts': 'Emergency Info',
    'upcoming_appointments': 'Upcoming Appointments',
    'recent_records': 'Recent Records',
    'view_all': 'View All',
    'no_upcoming_appointments': 'No upcoming appointments scheduled',
    'no_recent_records': 'No recent medical records found',
    'health_records': 'Health Records',
    'medical': 'Medical',
    'dental': 'Dental',
    'vision': 'Vision',
    'member_since': 'Member since',
    'provider_not_registered': 'Provider not registered?',
    'invite_provider': 'Click here to invite your provider to CareID',

    // Health ID Wallet
    'health_id_wallet': 'Health ID Wallet',
    'download_pdf': 'Download PDF',
    'share_qr': 'Share QR Code',
    'patient_credentials': 'Patient Credentials',
    'add_google_wallet': 'Add to Google Wallet',
    'add_apple_wallet': 'Add to Apple Wallet',

    // Profile & Settings Hub
    'profile': 'Profile',
    'language': 'Language',
    'account_settings': 'Account Settings',
    'personal_info': 'Personal Information',
    'insurance_details': 'Insurance Details',
    'dependents_pets': 'Dependents & Pets',
    'security_privacy': 'Security & Privacy',
    'active_sessions': 'Active Sessions',
    'consent_management': 'Consent Management',
    'download_data': 'Export My Data',
    'delete_account': 'Delete Account',
    'logout': 'Log Out',
    'logout_title': 'Log Out',
    'logout_confirm': 'Are you sure you want to log out of CareID?',
    'delete_account_confirm': 'This will irreversibly erase all your medical records and digital health cards. Are you sure?',
    'delete_forever': 'Delete Forever',
    'version': 'Version',
    'terms_privacy': 'Terms & Privacy Policy',
    'support_center': 'Support Center',
    'support_subtitle': '24/7 dedicated medical help',
    'account_actions': 'Account Actions',
    'medical_information': 'Medical Information',
    'edit_profile': 'Edit Profile',
    'health_card': 'Card',
    'family': 'Family',
    'qr': 'QR',
    'secure': 'Secure',
    'biometric_login': 'Biometric Login',

    // Personal Info
    'name': 'Name',
    'date_of_birth': 'Date of Birth',
    'blood_group': 'Blood Group',
    'address': 'Address',
    'email': 'Email',
    'phone': 'Phone',
    'gender': 'Gender',
    'not_provided': 'Not provided',
    'verified': 'VERIFIED',
    'member': 'Member',

    // Common Actions & Dialogs
    'cancel': 'Cancel',
    'save': 'Save',
    'confirm': 'Confirm',
    'delete': 'Delete',
    'edit': 'Edit',
    'retry': 'Retry',
    'close': 'Close',
    'done': 'Done',
    'search': 'Search',
    'filter': 'Filter',
    'all': 'All',
    'status': 'Status',
    'active': 'Active',
    'inactive': 'Inactive',
    'loading': 'Loading...',
    'success': 'Success',
    'error': 'Error',
    'back': 'Back',
    'next': 'Next',
    'submit': 'Submit',
    'update': 'Update',
    'add': 'Add',
    'remove': 'Remove',
    'share': 'Share',
    'download': 'Download',
    'upload': 'Upload',
    'scan': 'Scan',
    'capture': 'Capture',
    'preview': 'Preview',
    'or': 'OR',
    'yes': 'Yes',
    'no': 'No',

    // Insurance
    'my_insurance': 'My Insurance',
    'add_insurance': 'Add Insurance',
    'policy_number': 'Policy Number',
    'group_number': 'Group Number',
    'provider': 'Provider',
    'member_name': 'Member Name',
    'effective_date': 'Effective Date',
    'expiration_date': 'Expiration Date',
    'copay': 'Copay',
    'share_policy': 'Share Policy',
    'digital_qr': 'Digital QR',
    'view_card': 'View Card',
    'download_card': 'Download Card',
    'no_insurance': 'No insurance cards added yet',
    'scan_insurance': 'Scan Insurance Card',
    'upload_from_gallery': 'Upload from Gallery',
    'browse_files': 'Browse Files',
    'capture_using_camera': 'Capture using Camera',
    'start_scan': 'Start Scan',

    // Records
    'health_records_title': 'Health Records',
    'add_record': 'Add Record',
    'no_records': 'No records found',
    'record_type': 'Record Type',
    'record_date': 'Record Date',
    'doctor_name': 'Doctor Name',
    'hospital': 'Hospital',
    'diagnosis': 'Diagnosis',
    'notes': 'Notes',
    'lab_report': 'Lab Report',
    'prescription': 'Prescription',
    'imaging': 'Imaging',
    'other': 'Other',

    // Appointments
    'appointments': 'Appointments',
    'my_appointments': 'My Appointments',
    'book_appointment': 'Book Appointment',
    'upcoming': 'Upcoming',
    'past': 'Past',
    'cancelled': 'Cancelled',
    'no_appointments': 'No appointments found',
    'appointment_date': 'Appointment Date',
    'appointment_time': 'Appointment Time',
    'appointment_type': 'Appointment Type',
    'appointment_status': 'Status',
    'confirmed': 'Confirmed',
    'pending': 'Pending',
    'reschedule': 'Reschedule',
    'cancel_appointment': 'Cancel Appointment',
    'book_now': 'Book Now',

    // Doctors
    'find_doctor': 'Find a Doctor',
    'my_doctors': 'My Doctors',
    'doctor_profile': 'Doctor Profile',
    'specialty': 'Specialty',
    'available': 'Available',
    'no_doctors': 'No doctors found',

    // Notifications
    'notifications': 'Notifications',
    'unread': 'Unread',
    'medication': 'Medication',
    'no_notifications': 'No notifications to display',
    'mark_all_read': 'Mark all as read',

    // Consents & Sessions
    'consents': 'Consents',
    'revoke_consent': 'Revoke Consent',
    'active_devices': 'Active Devices',
    'revoke_session': 'Revoke Session',
    'revoke_all_sessions': 'Revoke All Other Sessions',
    'session_location': 'Location',
    'session_device': 'Device',
    'last_active': 'Last Active',
    'current_session': 'Current Session',

    // Security
    'change_pin': 'Change PIN',
    'two_factor_auth': '2-Factor Authentication',
    'login_history': 'Login History',
    'security_settings': 'Security Settings',

    // Emergency
    'emergency_info': 'Emergency Info',
    'emergency_contact': 'Emergency Contact',
    'allergies': 'Allergies',
    'medications': 'Current Medications',
    'blood_type': 'Blood Type',
    'organ_donor': 'Organ Donor',

    // Pets
    'my_pets': 'My Pets',
    'add_pet': 'Add Pet',
    'pet_name': 'Pet Name',
    'pet_species': 'Species',
    'pet_breed': 'Breed',
    'pet_age': 'Age',
    'pet_records': 'Pet Health Records',
    'no_pets': 'No pets added yet',

    // Onboarding
    'get_started': 'Get Started',
    'skip': 'Skip',
    'continue_btn': 'Continue',
    'welcome_to_careid': 'Welcome to CareID',
    'setup_profile': 'Set Up Your Profile',
    'privacy_title': 'Privacy & Consent',
    'privacy_body': 'CareID protects your health data with AES-256 encryption.',

    // QR
    'my_qr': 'My QR Code',
    'scan_to_verify': 'Scan to Verify',
    'qr_expires': 'QR expires in',
    'share_qr_code': 'Share QR Code',
    'access_history': 'Access History',
    'manage_access': 'Manage Access',

    // Family
    'my_family': 'My Family',
    'add_family_member': 'Add Family Member',
    'family_member': 'Family Member',
    'relationship': 'Relationship',
    'shared_records': 'Shared Records',
    'pending_invitations': 'Pending Invitations',
    'no_family': 'No family members added yet',
    'invite_sent': 'Invitation Sent',

    // OCR / Scan
    'processing': 'Processing...',
    'ocr_processing': 'Extracting Information',
    'ocr_success': 'Information Extracted',
    'review_details': 'Review Details',
    'confirm_save': 'Confirm & Save',
    'retake': 'Retake',
    'use_this': 'Use This',

    // Doctors & Chat
    'doctors_providers_title': 'Doctors/ Providers',
    'find_manage_doctors': 'Find and manage doctors connected to CareID',
    'doctor_chat': 'Doctor Chat',

    // Medical Information & Measurements
    'vault_summary': 'Vault Summary',
    'body_measurements': 'BODY MEASUREMENTS',
    'height_label': 'Height',
    'weight_label': 'Weight',
    'not_recorded': 'Not recorded',
    'not_available': 'Not available',
    'last_updated': 'Last updated',

    // Records Sync & Badges
    'last_sync': 'Last Sync',
    'unavailable': 'Unavailable',
    'careid_health_vault': 'CareID Health Vault',
    'encrypted_access': 'Encrypted Access',

    // Security, Support & Legal
    'vault_protection': 'Vault Protection',
    'biometric_unlock': 'Biometric Unlock',
    'session_management': 'SESSION MANAGEMENT',
    'no_active_sessions': 'No active sessions found',
    'checking_sessions': 'Checking active sessions...',
    'session_unavailable': 'Session status unavailable',
    'new_ticket': 'New Ticket',
    'no_support_tickets': 'No Support Tickets Yet',
  };

  // ── Spanish ────────────────────────────────────────────────────────────────
  static const Map<String, String> _spanishStrings = {
    // Auth & Login
    'app_name': 'CareID Paciente',
    'app_tagline': 'Su trayectoria de salud simplificada',
    'welcome_back': 'Bienvenido de nuevo',
    'login_subtitle': 'Acceso seguro a su ecosistema médico.',
    'phone_number': 'Número de móvil',
    'enter_phone': 'Ingrese su número móvil',
    'send_otp': 'Enviar código',
    'sending_otp': 'Enviando código...',
    'agree_terms': 'Al continuar, acepta nuestros Términos de servicio y Política de privacidad',
    'verify_phone': 'Verificar cuenta',
    'enter_code': 'Ingrese el código de 6 dígitos enviado a',
    'verify_proceed': 'Verificar y continuar',
    'verifying': 'Verificando...',
    'didnt_receive': '¿No recibió el código? ',
    'resend_otp': 'Reenviar código',
    'resend_in': 'Reenviar en',
    'resend_code': 'Reenviar código',
    'login_with_biometrics': 'Iniciar con biometría',
    'create_account': 'Crear cuenta',
    'dont_have_vault': '¿No tienes una cuenta? ',
    'need_help': '¿Necesita ayuda?',
    'wait': 'Espere',

    // Navigation
    'nav_home': 'Inicio',
    'nav_records': 'Registros',
    'nav_doctors': 'Médico',
    'nav_insurance': 'Seguros',
    'nav_profile': 'Perfil',

    // Home Screen
    'home_title': 'CareID',
    'digital_health_id': 'ID de Salud Digital',
    'add_to_wallet': 'Añadir a billetera',
    'quick_actions': 'Acciones rápidas',
    'scan_qr': 'Escanear QR',
    'upload_record': 'Subir registro',
    'insurance_card': 'Tarjeta de seguro',
    'emergency_contacts': 'Info de emergencia',
    'upcoming_appointments': 'Próximas citas',
    'recent_records': 'Registros recientes',
    'view_all': 'Ver todos',
    'no_upcoming_appointments': 'No hay citas programadas próximamente',
    'no_recent_records': 'No se encontraron registros médicos recientes',
    'health_records': 'Registros de salud',
    'medical': 'Médico',
    'dental': 'Dental',
    'vision': 'Visión',
    'member_since': 'Miembro desde',
    'provider_not_registered': '¿Proveedor no registrado?',
    'invite_provider': 'Haga clic aquí para invitar a su proveedor a CareID',

    // Health ID Wallet
    'health_id_wallet': 'Billetera de ID de Salud',
    'download_pdf': 'Descargar PDF',
    'share_qr': 'Compartir QR',
    'patient_credentials': 'Credenciales del paciente',
    'add_google_wallet': 'Añadir a Google Wallet',
    'add_apple_wallet': 'Añadir a Apple Wallet',

    // Profile & Settings Hub
    'profile': 'Perfil',
    'language': 'Idioma',
    'account_settings': 'Configuración de cuenta',
    'personal_info': 'Información personal',
    'insurance_details': 'Detalles del seguro',
    'dependents_pets': 'Dependientes y mascotas',
    'security_privacy': 'Seguridad y privacidad',
    'active_sessions': 'Sesiones activas',
    'consent_management': 'Gestión de consentimientos',
    'download_data': 'Exportar mis datos',
    'delete_account': 'Eliminar cuenta',
    'logout': 'Cerrar sesión',
    'logout_title': 'Cerrar sesión',
    'logout_confirm': '¿Está seguro de que desea cerrar sesión en CareID?',
    'delete_account_confirm': 'Esto borrará irreversiblemente todos sus registros médicos. ¿Está seguro?',
    'delete_forever': 'Eliminar para siempre',
    'version': 'Versión',
    'terms_privacy': 'Términos y política de privacidad',
    'support_center': 'Centro de soporte',
    'support_subtitle': 'Ayuda médica dedicada 24/7',
    'account_actions': 'Acciones de cuenta',
    'medical_information': 'Información médica',
    'edit_profile': 'Editar perfil',
    'health_card': 'Tarjeta',
    'family': 'Familia',
    'qr': 'QR',
    'secure': 'Seguro',
    'biometric_login': 'Inicio con biometría',

    // Personal Info
    'name': 'Nombre',
    'date_of_birth': 'Fecha de nacimiento',
    'blood_group': 'Grupo sanguíneo',
    'address': 'Dirección',
    'email': 'Correo electrónico',
    'phone': 'Teléfono',
    'gender': 'Género',
    'not_provided': 'No proporcionado',
    'verified': 'VERIFICADO',
    'member': 'Miembro',

    // Common Actions & Dialogs
    'cancel': 'Cancelar',
    'save': 'Guardar',
    'confirm': 'Confirmar',
    'delete': 'Eliminar',
    'edit': 'Editar',
    'retry': 'Reintentar',
    'close': 'Cerrar',
    'done': 'Listo',
    'search': 'Buscar',
    'filter': 'Filtrar',
    'all': 'Todos',
    'status': 'Estado',
    'active': 'Activo',
    'inactive': 'Inactivo',
    'loading': 'Cargando...',
    'success': 'Éxito',
    'error': 'Error',
    'back': 'Atrás',
    'next': 'Siguiente',
    'submit': 'Enviar',
    'update': 'Actualizar',
    'add': 'Agregar',
    'remove': 'Quitar',
    'share': 'Compartir',
    'download': 'Descargar',
    'upload': 'Subir',
    'scan': 'Escanear',
    'capture': 'Capturar',
    'preview': 'Vista previa',
    'or': 'O',
    'yes': 'Sí',
    'no': 'No',

    // Insurance
    'my_insurance': 'Mi seguro',
    'add_insurance': 'Agregar seguro',
    'policy_number': 'Número de póliza',
    'group_number': 'Número de grupo',
    'provider': 'Aseguradora',
    'member_name': 'Nombre del afiliado',
    'effective_date': 'Fecha de vigencia',
    'expiration_date': 'Fecha de vencimiento',
    'copay': 'Copago',
    'share_policy': 'Compartir póliza',
    'digital_qr': 'QR digital',
    'view_card': 'Ver tarjeta',
    'download_card': 'Descargar tarjeta',
    'no_insurance': 'Aún no hay tarjetas de seguro',
    'scan_insurance': 'Escanear tarjeta de seguro',
    'upload_from_gallery': 'Subir desde galería',
    'browse_files': 'Explorar archivos',
    'capture_using_camera': 'Capturar con cámara',
    'start_scan': 'Iniciar escaneo',

    // Records
    'health_records_title': 'Registros de salud',
    'add_record': 'Agregar registro',
    'no_records': 'No se encontraron registros',
    'record_type': 'Tipo de registro',
    'record_date': 'Fecha del registro',
    'doctor_name': 'Nombre del médico',
    'hospital': 'Hospital',
    'diagnosis': 'Diagnóstico',
    'notes': 'Notas',
    'lab_report': 'Informe de laboratorio',
    'prescription': 'Prescripción',
    'imaging': 'Imágenes',
    'other': 'Otro',

    // Appointments
    'appointments': 'Citas',
    'my_appointments': 'Mis citas',
    'book_appointment': 'Reservar cita',
    'upcoming': 'Próximas',
    'past': 'Pasadas',
    'cancelled': 'Canceladas',
    'no_appointments': 'No se encontraron citas',
    'appointment_date': 'Fecha de la cita',
    'appointment_time': 'Hora de la cita',
    'appointment_type': 'Tipo de cita',
    'appointment_status': 'Estado',
    'confirmed': 'Confirmada',
    'pending': 'Pendiente',
    'reschedule': 'Reprogramar',
    'cancel_appointment': 'Cancelar cita',
    'book_now': 'Reservar ahora',

    // Doctors
    'find_doctor': 'Buscar médico',
    'my_doctors': 'Mis médicos',
    'doctor_profile': 'Perfil del médico',
    'specialty': 'Especialidad',
    'available': 'Disponible',
    'no_doctors': 'No se encontraron médicos',

    // Notifications
    'notifications': 'Notificaciones',
    'unread': 'No leídas',
    'medication': 'Medicamentos',
    'no_notifications': 'No hay notificaciones',
    'mark_all_read': 'Marcar todo como leído',

    // Consents & Sessions
    'consents': 'Consentimientos',
    'revoke_consent': 'Revocar consentimiento',
    'active_devices': 'Dispositivos activos',
    'revoke_session': 'Revocar sesión',
    'revoke_all_sessions': 'Revocar todas las demás sesiones',
    'session_location': 'Ubicación',
    'session_device': 'Dispositivo',
    'last_active': 'Última actividad',
    'current_session': 'Sesión actual',

    // Security
    'change_pin': 'Cambiar PIN',
    'two_factor_auth': 'Autenticación de 2 factores',
    'login_history': 'Historial de inicio de sesión',
    'security_settings': 'Configuración de seguridad',

    // Emergency
    'emergency_info': 'Info de emergencia',
    'emergency_contact': 'Contacto de emergencia',
    'allergies': 'Alergias',
    'medications': 'Medicamentos actuales',
    'blood_type': 'Tipo de sangre',
    'organ_donor': 'Donante de órganos',

    // Pets
    'my_pets': 'Mis mascotas',
    'add_pet': 'Agregar mascota',
    'pet_name': 'Nombre de la mascota',
    'pet_species': 'Especie',
    'pet_breed': 'Raza',
    'pet_age': 'Edad',
    'pet_records': 'Registros de salud de mascotas',
    'no_pets': 'Aún no hay mascotas',

    // Onboarding
    'get_started': 'Comenzar',
    'skip': 'Omitir',
    'continue_btn': 'Continuar',
    'welcome_to_careid': 'Bienvenido a CareID',
    'setup_profile': 'Configurar su perfil',
    'privacy_title': 'Privacidad y consentimiento',
    'privacy_body': 'CareID protege sus datos de salud con cifrado AES-256.',

    // QR
    'my_qr': 'Mi código QR',
    'scan_to_verify': 'Escanear para verificar',
    'qr_expires': 'El QR expira en',
    'share_qr_code': 'Compartir código QR',
    'access_history': 'Historial de acceso',
    'manage_access': 'Gestionar acceso',

    // Family
    'my_family': 'Mi familia',
    'add_family_member': 'Agregar familiar',
    'family_member': 'Familiar',
    'relationship': 'Relación',
    'shared_records': 'Registros compartidos',
    'pending_invitations': 'Invitaciones pendientes',
    'no_family': 'Aún no hay familiares',
    'invite_sent': 'Invitación enviada',

    // OCR / Scan
    'processing': 'Procesando...',
    'ocr_processing': 'Extrayendo información',
    'ocr_success': 'Información extraída',
    'review_details': 'Revisar detalles',
    'confirm_save': 'Confirmar y guardar',
    'retake': 'Volver a tomar',
    'use_this': 'Usar esta',

    // Doctors & Chat
    'doctors_providers_title': 'Médicos / Proveedores',
    'find_manage_doctors': 'Encuentra y gestiona médicos conectados a CareID',
    'doctor_chat': 'Chat con el médico',

    // Medical Information & Measurements
    'vault_summary': 'Resumen de bóveda',
    'body_measurements': 'MEDIDAS CORPORALES',
    'height_label': 'Estatura',
    'weight_label': 'Peso',
    'not_recorded': 'No registrado',
    'not_available': 'No disponible',
    'last_updated': 'Última actualización',

    // Records Sync & Badges
    'last_sync': 'Última sinc.',
    'unavailable': 'No disponible',
    'careid_health_vault': 'Bóveda de Salud CareID',
    'encrypted_access': 'Acceso cifrado',

    // Security, Support & Legal
    'vault_protection': 'Protección de bóveda',
    'biometric_unlock': 'Desbloqueo biométrico',
    'session_management': 'GESTIÓN DE SESIONES',
    'no_active_sessions': 'No se encontraron sesiones activas',
    'checking_sessions': 'Verificando sesiones activas...',
    'session_unavailable': 'Estado de sesión no disponible',
    'new_ticket': 'Nuevo ticket',
    'no_support_tickets': 'Aún no hay tickets de soporte',
  };
}

// ── BuildContext extension ────────────────────────────────────────────────────
// context.tr('key') resolves through InheritedNotifier so the calling widget
// registers a dependency and rebuilds automatically on language change.
extension LocalizationExtension on BuildContext {
  String tr(String key) => AppLocaleScope.of(this).translate(key);
  bool get isSpanish => AppLocaleScope.of(this).isSpanish;
  String get currentLanguage => AppLocaleScope.of(this).currentLanguage;
}
