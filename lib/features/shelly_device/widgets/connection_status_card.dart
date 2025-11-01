import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';

class ConnectionStatusCard extends StatelessWidget {
  final String connectionStatus;
  final bool isTestingConnection;
  final VoidCallback onTestConnection;
  
  const ConnectionStatusCard({
    super.key,
    required this.connectionStatus,
    required this.isTestingConnection,
    required this.onTestConnection,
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
              'Connection Status',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppConstants.smallSpacing),
            Text(connectionStatus),
            const SizedBox(height: AppConstants.smallSpacing + 4),
            ElevatedButton.icon(
              onPressed: isTestingConnection ? null : onTestConnection,
              icon: isTestingConnection 
                ? const SizedBox(
                    width: AppConstants.progressIndicatorSize,
                    height: AppConstants.progressIndicatorSize,
                    child: CircularProgressIndicator(
                      strokeWidth: AppConstants.progressIndicatorStroke,
                    ),
                  )
                : const Icon(Icons.wifi_find),
              label: Text(isTestingConnection ? 'Testing...' : 'Test Connection'),
            ),
          ],
        ),
      ),
    );
  }
}
