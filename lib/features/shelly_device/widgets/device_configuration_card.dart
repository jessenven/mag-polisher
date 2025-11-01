import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';

class DeviceConfigurationCard extends StatelessWidget {
  final TextEditingController ipController;
  final VoidCallback onIpChanged;
  
  const DeviceConfigurationCard({
    super.key,
    required this.ipController,
    required this.onIpChanged,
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
              'Device Configuration',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppConstants.largeSpacing),
            TextField(
              controller: ipController,
              decoration: const InputDecoration(
                labelText: 'Shelly Device IP Address',
                hintText: AppConstants.defaultDeviceIp,
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => onIpChanged(),
            ),
            const SizedBox(height: AppConstants.smallSpacing + 4),
            Row(
              children: [
                Icon(
                  Icons.api,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: AppConstants.smallSpacing),
                Expanded(
                  child: Text(
                    AppConstants.protocolDescription,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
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
