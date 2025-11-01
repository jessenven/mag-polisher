import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';

class QuickControlsCard extends StatelessWidget {
  final bool isGettingInfo;
  final bool isGettingStatus;
  final bool isTestingSwitch;
  final VoidCallback onDeviceInfo;
  final VoidCallback onRefreshStatus;
  final VoidCallback onToggleSwitch;
  
  const QuickControlsCard({
    super.key,
    required this.isGettingInfo,
    required this.isGettingStatus,
    required this.isTestingSwitch,
    required this.onDeviceInfo,
    required this.onRefreshStatus,
    required this.onToggleSwitch,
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
              'Quick Controls',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppConstants.smallSpacing + 4),
            Wrap(
              spacing: AppConstants.smallSpacing,
              children: [
                ElevatedButton.icon(
                  onPressed: isGettingInfo ? null : onDeviceInfo,
                  icon: isGettingInfo 
                    ? const SizedBox(
                        width: AppConstants.progressIndicatorSize, 
                        height: AppConstants.progressIndicatorSize, 
                        child: CircularProgressIndicator(
                          strokeWidth: AppConstants.progressIndicatorStroke,
                        )
                      )
                    : const Icon(Icons.info_outline),
                  label: const Text('Device Info'),
                ),
                ElevatedButton.icon(
                  onPressed: isGettingStatus ? null : onRefreshStatus,
                  icon: isGettingStatus 
                    ? const SizedBox(
                        width: AppConstants.progressIndicatorSize, 
                        height: AppConstants.progressIndicatorSize, 
                        child: CircularProgressIndicator(
                          strokeWidth: AppConstants.progressIndicatorStroke,
                        )
                      )
                    : const Icon(Icons.refresh),
                  label: const Text('Refresh'),
                ),
                ElevatedButton.icon(
                  onPressed: isTestingSwitch ? null : onToggleSwitch,
                  icon: isTestingSwitch 
                    ? const SizedBox(
                        width: AppConstants.progressIndicatorSize, 
                        height: AppConstants.progressIndicatorSize, 
                        child: CircularProgressIndicator(
                          strokeWidth: AppConstants.progressIndicatorStroke,
                        )
                      )
                    : const Icon(Icons.toggle_on),
                  label: const Text('Toggle'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
