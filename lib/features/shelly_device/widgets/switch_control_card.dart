import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/device_utils.dart';

class SwitchControlCard extends StatelessWidget {
  final bool switchState;
  final bool isTestingSwitch;
  final Function(bool) onSetSwitchState;
  
  const SwitchControlCard({
    super.key,
    required this.switchState,
    required this.isTestingSwitch,
    required this.onSetSwitchState,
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
              'Switch Control',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppConstants.smallSpacing + 4),
            Row(
              children: [
                Icon(
                  switchState ? Icons.lightbulb : Icons.lightbulb_outline,
                  color: switchState ? AppTheme.warningColor : Colors.grey,
                  size: 32,
                ),
                const SizedBox(width: AppConstants.smallSpacing + 4),
                Text(
                  'Switch 0: ${DeviceUtils.formatSwitchState(switchState)}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: isTestingSwitch ? null : () => onSetSwitchState(true),
                  icon: const Icon(Icons.power_settings_new, color: AppTheme.successColor),
                  label: const Text('ON'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: switchState ? AppTheme.successBackground : null,
                  ),
                ),
                const SizedBox(width: AppConstants.smallSpacing),
                ElevatedButton.icon(
                  onPressed: isTestingSwitch ? null : () => onSetSwitchState(false),
                  icon: const Icon(Icons.power_settings_new, color: AppTheme.errorColor),
                  label: const Text('OFF'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: !switchState ? AppTheme.errorBackground : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
