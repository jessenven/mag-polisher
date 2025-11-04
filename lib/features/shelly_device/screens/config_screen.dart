import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../models/app_config.dart';
import '../services/config_service.dart';

class ConfigScreen extends StatefulWidget {
  const ConfigScreen({super.key});

  @override
  State<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends State<ConfigScreen> {
  final _formKey = GlobalKey<FormState>();
  final _configService = ConfigService();
  
  // Form controllers
  late TextEditingController _deviceIpController;
  late TextEditingController _minutesBetweenPausesController;
  late TextEditingController _secondsToPauseController;
  
  // Form state
  bool _isLoading = true;
  bool _isSaving = false;
  bool _hasUnsavedChanges = false;
  bool _useSimulatedDevice = true;

  @override
  void initState() {
    super.initState();
    _initializeControllers();
    _loadCurrentConfig();
  }

  void _initializeControllers() {
    _deviceIpController = TextEditingController();
    _minutesBetweenPausesController = TextEditingController();
    _secondsToPauseController = TextEditingController();
    
    // Add listeners to detect changes
    _deviceIpController.addListener(_onFormChanged);
    _minutesBetweenPausesController.addListener(_onFormChanged);
    _secondsToPauseController.addListener(_onFormChanged);
  }

  void _onFormChanged() {
    if (!_hasUnsavedChanges) {
      setState(() {
        _hasUnsavedChanges = true;
      });
    }
  }

  Future<void> _loadCurrentConfig() async {
    try {
      final config = await _configService.loadConfig();
      
      setState(() {
        _deviceIpController.text = config.deviceIp;
        _minutesBetweenPausesController.text = config.minutesBetweenPauses.toString();
        _secondsToPauseController.text = config.secondsToPause.toString();
        _useSimulatedDevice = config.useSimulatedDevice;
        _isLoading = false;
        _hasUnsavedChanges = false;
      });
    } catch (e) {
      _showSnackBar('Failed to load configuration: $e', AppTheme.errorColor);
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _saveConfig() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final config = AppConfig(
        deviceIp: _deviceIpController.text.trim(),
        minutesBetweenPauses: int.parse(_minutesBetweenPausesController.text),
        secondsToPause: int.parse(_secondsToPauseController.text),
        useSimulatedDevice: _useSimulatedDevice,
      );

      await _configService.saveConfig(config);
      
      setState(() {
        _hasUnsavedChanges = false;
        _isSaving = false;
      });
      
      _showSnackBar('Configuration saved successfully!', AppTheme.successColor);
    } catch (e) {
      setState(() {
        _isSaving = false;
      });
      _showSnackBar('Failed to save configuration: $e', AppTheme.errorColor);
    }
  }

  Future<void> _saveSimulationSettingOnly() async {
    try {
      // Get current config
      final currentConfig = await _configService.loadConfig();
      
      // Update only the simulation setting
      final newConfig = currentConfig.copyWith(useSimulatedDevice: _useSimulatedDevice);
      await _configService.saveConfig(newConfig);
      
      // Notify running foreground service if it exists
      final isServiceRunning = await FlutterForegroundTask.isRunningService;
      if (isServiceRunning) {
        FlutterForegroundTask.sendDataToTask({
          'command': 'updateConfig',
          'useSimulatedDevice': _useSimulatedDevice,
        });
      }
      
      _showSnackBar(
        _useSimulatedDevice ? 'Switched to simulated device' : 'Switched to real device',
        _useSimulatedDevice ? Colors.orange : Colors.green,
      );
    } catch (e) {
      _showSnackBar('Failed to update setting: $e', AppTheme.errorColor);
    }
  }

  Future<void> _resetToDefaults() async {
    final confirmed = await _showConfirmationDialog(
      'Reset to Defaults',
      'This will reset all settings to their default values. Are you sure?',
    );

    if (confirmed) {
      try {
        await _configService.resetToDefaults();
        await _loadCurrentConfig();
        _showSnackBar('Settings reset to defaults', AppTheme.infoColor);
      } catch (e) {
        _showSnackBar('Failed to reset settings: $e', AppTheme.errorColor);
      }
    }
  }

  Future<bool> _showConfirmationDialog(String title, String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Confirm'),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.errorColor,
              ),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  void _showSnackBar(String message, Color color) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: color,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Future<bool> _onWillPop() async {
    if (_hasUnsavedChanges) {
      final shouldSave = await _showConfirmationDialog(
        'Unsaved Changes',
        'You have unsaved changes. Do you want to save them before leaving?',
      );
      
      if (shouldSave) {
        await _saveConfig();
      }
    }
    return true;
  }

  @override
  void dispose() {
    _deviceIpController.dispose();
    _minutesBetweenPausesController.dispose();
    _secondsToPauseController.dispose();
    super.dispose();
  }

  Widget _buildDeviceSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.wifi, color: Theme.of(context).primaryColor, size: 24),
                const SizedBox(width: 8),
                Text(
                  'Device Connection',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppConstants.largeSpacing),
            TextFormField(
              controller: _deviceIpController,
              decoration: const InputDecoration(
                labelText: 'Device IP Address',
                hintText: '192.168.1.127',
                prefixIcon: Icon(Icons.router),
                border: OutlineInputBorder(),
                helperText: 'Enter the IP address of your Shelly device',
              ),
              keyboardType: TextInputType.text,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter an IP address';
                }
                // Basic IP validation
                final ipPattern = RegExp(r'^(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$');
                if (!ipPattern.hasMatch(value.trim())) {
                  return 'Please enter a valid IP address';
                }
                return null;
              },
            ),
            const SizedBox(height: AppConstants.largeSpacing),
            SwitchListTile(
              title: const Text('Use Simulated Device'),
              subtitle: Text(
                _useSimulatedDevice 
                  ? '🔴 Device control simulated (for testing)'
                  : '🟢 Real device control enabled',
              ),
              value: _useSimulatedDevice,
              onChanged: (value) async {
                setState(() {
                  _useSimulatedDevice = value;
                  _hasUnsavedChanges = true;
                });
                
                // Save and notify running service immediately
                await _saveSimulationSettingOnly();
              },
              secondary: Icon(
                _useSimulatedDevice ? Icons.bug_report : Icons.power,
                color: _useSimulatedDevice ? Colors.orange : Colors.green,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPauseSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.pause_circle_outline, color: AppTheme.warningColor, size: 24),
                const SizedBox(width: 8),
                Text(
                  'Auto-Pause Settings',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppConstants.largeSpacing),
            TextFormField(
              controller: _minutesBetweenPausesController,
              decoration: const InputDecoration(
                labelText: 'Minutes Between Pauses',
                hintText: '4',
                prefixIcon: Icon(Icons.schedule),
                border: OutlineInputBorder(),
                suffixText: 'minutes',
                helperText: 'How often to pause the device (1-60 minutes)',
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter minutes between pauses';
                }
                final minutes = int.tryParse(value.trim());
                if (minutes == null || minutes < 1 || minutes > 60) {
                  return 'Please enter a value between 1 and 60';
                }
                return null;
              },
            ),
            const SizedBox(height: AppConstants.largeSpacing),
            TextFormField(
              controller: _secondsToPauseController,
              decoration: const InputDecoration(
                labelText: 'Seconds to Pause',
                hintText: '10',
                prefixIcon: Icon(Icons.timer),
                border: OutlineInputBorder(),
                suffixText: 'seconds',
                helperText: 'How long to pause each time (1-60 seconds)',
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter seconds to pause';
                }
                final seconds = int.tryParse(value.trim());
                if (seconds == null || seconds < 1 || seconds > 60) {
                  return 'Please enter a value between 1 and 60';
                }
                return null;
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.cardPadding),
        child: Column(
          children: [
            // Save button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton.icon(
                onPressed: (_isSaving || _isLoading) ? null : _saveConfig,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.successColor,
                  foregroundColor: Colors.white,
                ),
                icon: _isSaving 
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.save),
                label: Text(_isSaving ? 'Saving...' : 'Save Configuration'),
              ),
            ),
            const SizedBox(height: AppConstants.smallSpacing),
            // Reset button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: OutlinedButton.icon(
                onPressed: (_isSaving || _isLoading) ? null : _resetToDefaults,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.errorColor,
                  side: BorderSide(color: AppTheme.errorColor),
                ),
                icon: const Icon(Icons.refresh),
                label: const Text('Reset to Defaults'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvoked: (didPop) => _onWillPop(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Configuration'),
          backgroundColor: Theme.of(context).colorScheme.inversePrimary,
          actions: [
            if (_hasUnsavedChanges)
              Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.warningColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.warningColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit, color: AppTheme.warningColor, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          'Unsaved',
                          style: TextStyle(
                            color: AppTheme.warningColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _formKey,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppConstants.defaultPadding),
                  child: Column(
                    children: [
                      _buildDeviceSection(),
                      const SizedBox(height: AppConstants.largeSpacing),
                      _buildPauseSection(),
                      const SizedBox(height: AppConstants.largeSpacing),
                      _buildActionButtons(),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
