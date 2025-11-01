import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';
import 'status_row.dart';

class DeviceStatusCard extends StatelessWidget {
  final String deviceModel;
  final String firmwareVersion;
  final String uptime;
  final String wifiNetwork;
  
  const DeviceStatusCard({
    super.key,
    required this.deviceModel,
    required this.firmwareVersion,
    required this.uptime,
    required this.wifiNetwork,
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
              'Device Status',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppConstants.smallSpacing + 4),
            Column(
              children: [
                StatusRow(label: 'Model', value: deviceModel, icon: Icons.devices),
                StatusRow(label: 'Firmware', value: firmwareVersion, icon: Icons.memory),
                StatusRow(label: 'Uptime', value: uptime, icon: Icons.timer),
                StatusRow(label: 'WiFi', value: wifiNetwork, icon: Icons.wifi),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
