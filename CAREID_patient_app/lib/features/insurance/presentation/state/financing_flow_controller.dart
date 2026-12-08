import 'package:flutter/foundation.dart';
import '../../data/financing_api_service.dart';

/// Shared state controller for the 4-step Treatment Financing flow:
/// Step 1: Select Procedure -> Step 2: Select Facility ->
/// Step 3: Select Financing Package -> Step 4: Review Calculation.
class FinancingFlowController extends ChangeNotifier {
  final FinancingApiService _api;

  FinancingFlowController({
    FinancingApiService? api,
    FinancingCatalogueData? initialCatalogue,
  }) : _api = api ?? FinancingApiService.instance {
    if (initialCatalogue != null) {
      _catalogue = initialCatalogue;
      _isLoadingCatalogue = false;
    }
  }

  FinancingCatalogueData? _catalogue;
  bool _isLoadingCatalogue = false;
  String? _catalogueError;

  ProcedureCatalogueItem? _selectedProcedure;
  FinancingFacilityItem? _selectedFacility;
  FinancingPackageItem? _selectedPackage;
  int? _selectedTenure;
  ApplicableOfferItem? _selectedOffer;

  final Map<String, FinancingCalculationResult> _calculationCache = {};
  bool _isCalculating = false;
  String? _calculationError;

  FinancingCatalogueData? get catalogue => _catalogue;
  bool get isLoadingCatalogue => _isLoadingCatalogue;
  String? get catalogueError => _catalogueError;

  ProcedureCatalogueItem? get selectedProcedure => _selectedProcedure;
  FinancingFacilityItem? get selectedFacility => _selectedFacility;
  FinancingPackageItem? get selectedPackage => _selectedPackage;
  int? get selectedTenure => _selectedTenure;
  ApplicableOfferItem? get selectedOffer => _selectedOffer;

  bool get isCalculating => _isCalculating;
  String? get calculationError => _calculationError;

  String? get _currentCalculationKey {
    final proc = _selectedProcedure;
    final fac = _selectedFacility;
    final pkg = _selectedPackage;
    final tenure = _selectedTenure;
    if (proc == null || fac == null || pkg == null || tenure == null) {
      return null;
    }
    return '${proc.code}|${fac.id}|${pkg.id}|$tenure|${_selectedOffer?.id ?? ''}';
  }

  FinancingCalculationResult? get currentCalculation {
    final key = _currentCalculationKey;
    if (key == null) return null;
    return _calculationCache[key];
  }

  void seedCalculationForTesting(FinancingCalculationResult result) {
    final key =
        '${result.procedureCode}|${result.facilityId}|${result.packageId}|${result.breakdown.tenureMonths}|${result.offerId ?? ''}';
    _calculationCache[key] = result;
  }

  Future<void> loadCatalogue({bool force = false}) async {
    if (_catalogue != null && !force) return;
    if (_isLoadingCatalogue) return;

    _isLoadingCatalogue = true;
    _catalogueError = null;
    notifyListeners();

    try {
      final data = await _api.getCatalogue();
      _catalogue = data;
      _isLoadingCatalogue = false;
      _reconcileSelectionsWithCatalogue(data);
      notifyListeners();
    } catch (e) {
      _isLoadingCatalogue = false;
      _catalogueError = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  void _reconcileSelectionsWithCatalogue(FinancingCatalogueData data) {
    if (_selectedProcedure != null &&
        !data.procedures.any((p) => p.id == _selectedProcedure!.id)) {
      _selectedProcedure = null;
    }
    if (_selectedFacility != null &&
        !data.facilities.any((f) => f.id == _selectedFacility!.id)) {
      _selectedFacility = null;
    }
    _reconcileDependentPackageAndOffer(data);
  }

  void _reconcileDependentPackageAndOffer(FinancingCatalogueData data) {
    final eligiblePkgs = data.eligiblePackagesFor(_selectedFacility);
    if (_selectedPackage != null &&
        !eligiblePkgs.any((p) => p.id == _selectedPackage!.id)) {
      _selectedPackage = null;
      _selectedTenure = null;
    }
    if (_selectedPackage != null &&
        (_selectedTenure == null ||
            !_selectedPackage!.tenureMonths.contains(_selectedTenure))) {
      _selectedTenure = _selectedPackage!.tenureMonths.isNotEmpty
          ? _selectedPackage!.tenureMonths.first
          : null;
    }

    if (_selectedProcedure != null && _selectedOffer != null) {
      final cur =
          data.effectiveCurrencyFor(_selectedProcedure!, _selectedFacility);
      final eligibleOffers = data.eligibleOffersFor(_selectedFacility, cur);
      if (!eligibleOffers.any((o) => o.id == _selectedOffer!.id)) {
        _selectedOffer = null;
      }
    } else if (_selectedProcedure == null) {
      _selectedOffer = null;
    }
  }

  void selectProcedure(ProcedureCatalogueItem procedure) {
    final changed = _selectedProcedure?.id != procedure.id;
    _selectedProcedure = procedure;
    if (changed && _catalogue != null) {
      // Clear incompatible dependent selections when procedure changes.
      _calculationError = null;
      _reconcileDependentPackageAndOffer(_catalogue!);
    }
    notifyListeners();
  }

  void selectFacility(FinancingFacilityItem facility) {
    final changed = _selectedFacility?.id != facility.id;
    _selectedFacility = facility;
    if (changed && _catalogue != null) {
      _calculationError = null;
      _reconcileDependentPackageAndOffer(_catalogue!);
    }
    notifyListeners();
  }

  void ensureDefaultPackageSelected() {
    final data = _catalogue;
    if (data == null) return;
    final eligible = data.eligiblePackagesFor(_selectedFacility);
    if (_selectedPackage == null && eligible.isNotEmpty) {
      _selectedPackage = eligible.first;
      _selectedTenure = _selectedPackage!.tenureMonths.isNotEmpty
          ? _selectedPackage!.tenureMonths.first
          : null;
    }
  }

  void selectPackage(FinancingPackageItem pkg) {
    _selectedPackage = pkg;
    if (_selectedTenure == null || !pkg.tenureMonths.contains(_selectedTenure)) {
      _selectedTenure =
          pkg.tenureMonths.isNotEmpty ? pkg.tenureMonths.first : null;
    }
    _calculationError = null;
    notifyListeners();
  }

  void selectTenure(int tenureMonths) {
    _selectedTenure = tenureMonths;
    _calculationError = null;
    notifyListeners();
  }

  void selectOffer(ApplicableOfferItem? offer) {
    _selectedOffer = offer;
    _calculationError = null;
    notifyListeners();
  }

  Future<FinancingCalculationResult?> calculateSelectedPlan({
    bool forceRefresh = false,
  }) async {
    final proc = _selectedProcedure;
    final fac = _selectedFacility;
    final pkg = _selectedPackage;
    final tenure = _selectedTenure;
    final key = _currentCalculationKey;

    if (proc == null || fac == null || pkg == null || tenure == null || key == null) {
      return null;
    }

    if (!forceRefresh && _calculationCache.containsKey(key)) {
      _calculationError = null;
      notifyListeners();
      return _calculationCache[key];
    }

    _isCalculating = true;
    _calculationError = null;
    notifyListeners();

    try {
      final result = await _api.calculatePlan(
        procedureCode: proc.code,
        facilityId: fac.id,
        packageId: pkg.id,
        tenureMonths: tenure,
        offerId: _selectedOffer?.id,
      );
      _calculationCache[key] = result;
      _isCalculating = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isCalculating = false;
      _calculationError = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return null;
    }
  }

  static String formatMoney(String currency, double amount) =>
      '$currency ${amount.toStringAsFixed(2)}';
}
