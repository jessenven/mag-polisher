import 'package:flutter/material.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/device_utils.dart';
import '../../../core/theme/app_theme.dart';
import '../models/device_state.dart';
import '../services/shelly_rpc_controller.dart';
import '../widgets/device_configuration_card.dart';
import '../widgets/connection_status_card.dart';
import '../widgets/quick_controls_card.dart';
import '../widgets/device_status_card.dart';
import '../widgets/switch_control_card.dart';
import '../widgets/test_results_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _ipController = 
      TextEditingController(text: AppConstants.defaultDeviceIp);
  
  DeviceState _deviceState = const DeviceState();
  TestResults _testResults = const TestResults();
  
  late ShellyRpcController _controller;

  @override
  void initState() {
    super.initState();
    _updateController();
  }

  void _updateController() {
    _controller = ShellyRpcController(
      deviceIp: _ipController.text,
      timeout: AppConstants.defaultTimeout,
    );
    _resetDeviceStates();
  }

  void _resetDeviceStates() {
    setState(() {
      _deviceState = _deviceState.reset();
      _testResults = _testResults.clear();
    });
  }

  Future<void> _testConnection() async {
    setState(() {
      _deviceState = _deviceState.copyWith(
        isTestingConnection: true,
        connectionStatus: AppConstants.statusTesting,
      );
    });

    try {
      final isConnected = await _controller.testConnection();
      
      setState(() {
        _deviceState = _deviceState.copyWith(
          connectionStatus: DeviceUtils.getStatusMessage(isConnected, null),
          isTestingConnection: false,
          isOnline: isConnected,
        );
      });
      
      // Auto-refresh device info when connected
      if (isConnected) {
        _quickDeviceInfo();
        _quickStatusRefresh();
      }
    } catch (e) {
      setState(() {
        _deviceState = _deviceState.copyWith(
          connectionStatus: DeviceUtils.getStatusMessage(false, e.toString()),
          isTestingConnection: false,
          isOnline: false,
        );
      });
    }
  }

  Future<void> _quickDeviceInfo() async {
    if (!_deviceState.isOnline) return;
    
    setState(() {
      _deviceState = _deviceState.copyWith(isGettingInfo: true);
    });
    
    try {
      final info = await _controller.getDeviceInfo();
      setState(() {
        _deviceState = _deviceState.copyWith(
          deviceModel: DeviceUtils.extractDeviceModel(info),
          firmwareVersion: DeviceUtils.extractFirmwareVersion(info),
        );
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to get device info: $e')),
        );
      }
    } finally {
      setState(() {
        _deviceState = _deviceState.copyWith(isGettingInfo: false);
      });
    }
  }

  Future<void> _quickStatusRefresh() async {
    if (!_deviceState.isOnline) return;
    
    setState(() {
      _deviceState = _deviceState.copyWith(isGettingStatus: true);
    });
    
    try {
      final status = await _controller.getDeviceStatus();
      
      setState(() {
        _deviceState = _deviceState.copyWith(
          uptime: DeviceUtils.extractUptimeString(status),
          switchState: DeviceUtils.extractSwitchState(status, 0),
        );
      });
      
      // Get WiFi status separately
      try {
        final wifiStatus = await _controller.getWiFiStatus();
        setState(() {
          _deviceState = _deviceState.copyWith(
            wifiNetwork: wifiStatus['ssid'] ?? AppConstants.unknownValue,
          );
        });
      } catch (e) {
        // WiFi status might not be available, that's okay
      }
      
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to get status: $e')),
        );
      }
    } finally {
      setState(() {
        _deviceState = _deviceState.copyWith(isGettingStatus: false);
      });
    }
  }

  Future<void> _quickToggleSwitch() async {
    if (!_deviceState.isOnline) return;
    
    setState(() {
      _deviceState = _deviceState.copyWith(isTestingSwitch: true);
    });
    
    try {
      await _controller.toggleSwitch(0);
      
      // Refresh status to get current state
      await Future.delayed(AppConstants.switchToggleDelay);
      _quickStatusRefresh();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Switch toggled successfully'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to toggle switch: $e')),
        );
      }
    } finally {
      setState(() {
        _deviceState = _deviceState.copyWith(isTestingSwitch: false);
      });
    }
  }

  Future<void> _setSwitchState(bool state) async {
    if (!_deviceState.isOnline) return;
    
    setState(() {
      _deviceState = _deviceState.copyWith(isTestingSwitch: true);
    });
    
    try {
      await _controller.setSwitch(0, state);
      setState(() {
        _deviceState = _deviceState.copyWith(switchState: state);
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Switch turned ${DeviceUtils.formatSwitchState(state)}'),
            backgroundColor: state ? AppTheme.successColor : AppTheme.warningColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to set switch: $e')),
        );
      }
    } finally {
      setState(() {
        _deviceState = _deviceState.copyWith(isTestingSwitch: false);
      });
    }
  }

  Future<void> _runComprehensiveTests() async {
    setState(() {
      _deviceState = _deviceState.copyWith(isRunningTests: true);
      _testResults = _testResults.copyWith(content: 'Running comprehensive tests...\n');
    });

    final StringBuffer results = StringBuffer();
    
    try {
      results.writeln('🚀 SIMPLIFIED SHELLY RPC CONTROLLER TEST');
      results.writeln('=' * 50);
      results.writeln('Device IP: ${_ipController.text}');
      results.writeln('Protocol: GET-based RPC');
      results.writeln('Time: ${DateTime.now()}\n');
      
      // Test connection
      results.writeln('1️⃣ Testing connection...');
      final isConnected = await _controller.testConnection();
      if (!isConnected) {
        results.writeln('❌ Device not reachable!');
        setState(() {
          _testResults = _testResults.copyWith(content: results.toString());
          _deviceState = _deviceState.copyWith(isRunningTests: false);
        });
        return;
      }
      results.writeln('✅ Device connected successfully!\n');

      // Get device information
      results.writeln('2️⃣ Getting device info...');
      final deviceInfo = await _controller.getDeviceInfo();
      results.writeln('✅ Device info received');
      if (deviceInfo.containsKey('model')) {
        results.writeln('   📱 Model: ${deviceInfo['model']}');
      }
      if (deviceInfo.containsKey('fw_id')) {
        results.writeln('   🔧 Firmware: ${deviceInfo['fw_id']}');
      }
      if (deviceInfo.containsKey('mac')) {
        results.writeln('   🔗 MAC: ${deviceInfo['mac']}');
      }
      
      // Get device status
      results.writeln('\n3️⃣ Getting device status...');
      final status = await _controller.getDeviceStatus();
      results.writeln('✅ Status received');
      if (status.containsKey('sys') && status['sys']['uptime'] != null) {
        final uptime = Duration(seconds: status['sys']['uptime']);
        results.writeln('   ⏱️ Uptime: ${DeviceUtils.formatUptime(uptime.inSeconds)}');
      }

      // Test switch control
      results.writeln('\n4️⃣ Testing switch control...');
      
      results.writeln('⚡ Turning switch 0 ON...');
      await _controller.setSwitch(0, true);
      results.writeln('✅ Switch turned ON');

      await Future.delayed(AppConstants.testDelay);

      results.writeln('⚡ Turning switch 0 OFF...');
      await _controller.setSwitch(0, false);
      results.writeln('✅ Switch turned OFF');

      results.writeln('\n🔄 Testing switch toggle...');
      await _controller.toggleSwitch(0);
      results.writeln('✅ Switch toggled successfully');

      // Get switch status
      results.writeln('\n5️⃣ Getting switch status...');
      try {
        final switchStatus = await _controller.getSwitchStatus(0);
        results.writeln('✅ Switch status received');
        if (switchStatus.containsKey('output')) {
          results.writeln('   🔌 Current state: ${DeviceUtils.formatSwitchState(switchStatus['output'])}');
        }
      } catch (e) {
        results.writeln('⚠️ Switch status unavailable: $e');
      }

      // Get WiFi status
      results.writeln('\n6️⃣ Getting WiFi status...');
      try {
        final wifiStatus = await _controller.getWiFiStatus();
        results.writeln('✅ WiFi status received');
        if (wifiStatus.containsKey('ssid')) {
          results.writeln('   📡 Network: ${wifiStatus['ssid']}');
        }
        if (wifiStatus.containsKey('ip')) {
          results.writeln('   🌐 IP Address: ${wifiStatus['ip']}');
        }
      } catch (e) {
        results.writeln('⚠️ WiFi status unavailable: $e');
      }

      // Test convenience method
      results.writeln('\n7️⃣ Testing convenience method...');
      try {
        final systemInfo = await _controller.call('Sys.GetStatus');
        if (systemInfo != null) {
          results.writeln('✅ Convenience method works');
          if (systemInfo.containsKey('uptime')) {
            results.writeln('   ⏱️ System uptime: ${systemInfo['uptime']} seconds');
          }
        }
      } catch (e) {
        results.writeln('⚠️ Convenience method failed: $e');
      }

      results.writeln('\n🎉 All tests completed successfully!');
      results.writeln('\n💡 SUMMARY:');
      results.writeln('✅ Using simplified GET-only RPC controller');
      results.writeln('✅ All requests use HTTP GET with query parameters');
      results.writeln('✅ Fast, clean, and compatible with Shelly devices');

    } catch (e) {
      results.writeln('\n❌ Test failed: $e');
    }

    setState(() {
      _testResults = _testResults.copyWith(content: results.toString());
      _deviceState = _deviceState.copyWith(isRunningTests: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text(AppConstants.homeTitle),
      ),
      body: Padding(
        padding: const EdgeInsets.all(AppConstants.defaultPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Device Configuration
            DeviceConfigurationCard(
              ipController: _ipController,
              onIpChanged: _updateController,
            ),
            
            const SizedBox(height: AppConstants.largeSpacing),
            
            // Connection status
            ConnectionStatusCard(
              connectionStatus: _deviceState.connectionStatus,
              isTestingConnection: _deviceState.isTestingConnection,
              onTestConnection: _testConnection,
            ),
            
            const SizedBox(height: AppConstants.largeSpacing),
            
            // Quick Controls Section (only show if device is online)
            if (_deviceState.isOnline) ...[
              QuickControlsCard(
                isGettingInfo: _deviceState.isGettingInfo,
                isGettingStatus: _deviceState.isGettingStatus,
                isTestingSwitch: _deviceState.isTestingSwitch,
                onDeviceInfo: _quickDeviceInfo,
                onRefreshStatus: _quickStatusRefresh,
                onToggleSwitch: _quickToggleSwitch,
              ),
              
              const SizedBox(height: AppConstants.largeSpacing),
              
              // Device Status Section
              DeviceStatusCard(
                deviceModel: _deviceState.deviceModel,
                firmwareVersion: _deviceState.firmwareVersion,
                uptime: _deviceState.uptime,
                wifiNetwork: _deviceState.wifiNetwork,
              ),
              
              const SizedBox(height: AppConstants.largeSpacing),
              
              // Switch Control Section
              SwitchControlCard(
                switchState: _deviceState.switchState,
                isTestingSwitch: _deviceState.isTestingSwitch,
                onSetSwitchState: _setSwitchState,
              ),
              
              const SizedBox(height: AppConstants.largeSpacing),
            ],
            
            // Test results
            Expanded(
              child: TestResultsCard(
                testResults: _testResults.content,
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _deviceState.isRunningTests ? null : _runComprehensiveTests,
        icon: _deviceState.isRunningTests 
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: AppConstants.progressIndicatorStroke, 
                color: Colors.white,
              ),
            )
          : const Icon(Icons.play_arrow),
        label: Text(_deviceState.isRunningTests ? 'Running...' : 'Run Tests'),
        backgroundColor: _deviceState.isRunningTests ? Colors.grey : null,
      ),
    );
  }

  @override
  void dispose() {
    _ipController.dispose();
    super.dispose();
  }
}
