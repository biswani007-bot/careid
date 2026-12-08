import 'package:flutter/material.dart';

import '../../data/financing_api_service.dart';
import 'financing_select_procedure_page.dart';

/// Entry route wrapper for Treatment Financing calculation flow.
/// Delegates to Step 1 ([FinancingSelectProcedurePage]) while preserving
/// [AppRoutes.financingOptionDetails] compatibility.
class FinancingOptionDetailsPage extends StatelessWidget {
  final FinancingCatalogueData? initialCatalogueForTesting;

  const FinancingOptionDetailsPage({
    super.key,
    this.initialCatalogueForTesting,
  });

  @override
  Widget build(BuildContext context) {
    return FinancingSelectProcedurePage(
      initialCatalogueForTesting: initialCatalogueForTesting,
    );
  }
}
