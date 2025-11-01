import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';

class TestResultsCard extends StatelessWidget {
  final String testResults;
  
  const TestResultsCard({
    super.key,
    required this.testResults,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Comprehensive Test Results',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppConstants.smallSpacing),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppConstants.smallSpacing + 4),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    testResults.isEmpty 
                      ? AppConstants.testResultsPlaceholder 
                      : testResults,
                    style: const TextStyle(
                      fontFamily: AppConstants.fontFamilyMonospace,
                      fontSize: AppConstants.testResultsFontSize,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
