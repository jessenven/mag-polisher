# 🏠 Mag Polisher - Simplified Shelly Device Controller

A **clean, fast, and simple** Flutter app for controlling Shelly WiFi devices using **GET-based RPC calls**.

## 🚀 **What This App Does**

- ✅ **Controls Shelly devices** using HTTP GET requests
- ✅ **Works with Gen2+ devices** including Gen4 
- ✅ **Simple, clean API** - no complexity, just results
- ✅ **Browser testable** - debug with URLs directly
- ✅ **Mobile optimized** - lightweight and fast

## 📁 **Project Structure (Clean & Simple)**

```
lib/
├── main.dart                    # 📱 Flutter app with device control UI
├── shelly_rpc_controller.dart   # 🎯 Simplified GET-only RPC controller  
└── simple_rpc_example.dart     # 📚 Usage examples

📄 test_simplified_rpc.dart     # 🧪 Test script
📄 SIMPLIFIED_RPC_CONTROLLER.md # 📖 Documentation
```

## 🎯 **Quick Start**

### **1. Install Dependencies:**
```bash
flutter pub get
```

### **2. Run the App:**
```bash
flutter run
```

### **3. Test the Controller (Console):**
```bash
dart test_simplified_rpc.dart
```

## 🌟 **Simple Usage**

### **Basic Switch Control:**
```dart
final controller = ShellyRpcController(deviceIp: '192.168.1.127');

// Simple commands
await controller.setSwitch(0, true);   // Turn ON
await controller.setSwitch(0, false);  // Turn OFF
await controller.toggleSwitch(0);      // Toggle
```

### **Universal Method:**
```dart
// One method for any RPC call
await controller.call('Switch.Set', {'id': 0, 'on': true});
await controller.call('WiFi.GetStatus');
await controller.call('Shelly.GetDeviceInfo');
```

### **Browser Testing:**
Test your device directly in a browser:
```
http://192.168.1.127/rpc/Shelly.GetDeviceInfo
http://192.168.1.127/rpc/Switch.Set?id=0&on=true
```

## 📱 **App Features**

- 🔧 **Device IP input** with protocol selection
- 📡 **Connection testing** and status display  
- ⚡ **Quick controls** - ON/OFF/Toggle buttons
- 📊 **Device information** display
- 🔍 **Network diagnostics** when needed

## 🏆 **Why This Controller is Better**

### **✅ Simplified (GET-Only)**
- Single request method, no POST complexity
- Clean API with automatic parameter conversion
- No JSON encoding/decoding overhead

### **⚡ Faster**
- Lightweight GET requests
- Better mobile performance
- Instant browser testing

### **🔧 More Compatible**
- Works with Gen2, Gen4, and newer devices
- Better device support across Shelly variants
- Standard RPC URL format

### **🧹 Cleaner Code**
- Removed 600+ lines of complexity
- Single controller instead of 3+ classes
- Simple, predictable API

## 🎯 **Perfect For**

- ✅ **Home automation** apps
- ✅ **IoT device control** 
- ✅ **Rapid prototyping**
- ✅ **Learning Shelly APIs**
- ✅ **Production apps** needing reliability

## 📚 **Documentation**

- **[SIMPLIFIED_RPC_CONTROLLER.md](SIMPLIFIED_RPC_CONTROLLER.md)** - Complete controller documentation
- **[simple_rpc_example.dart](lib/simple_rpc_example.dart)** - Usage examples
- **[test_simplified_rpc.dart](test_simplified_rpc.dart)** - Test script

## 🔐 **Authentication**

Fully supported:
```dart
final controller = ShellyRpcController(
  deviceIp: '192.168.1.127',
  username: 'admin',
  password: 'your_password',
);
```

## 🧪 **Testing**

```bash
# Test the controller
dart test_simplified_rpc.dart

# Run examples  
dart lib/simple_rpc_example.dart

# Run the Flutter app
flutter run
```

## 🎉 **Get Started!**

1. **Clone the project**
2. **Run `flutter pub get`**
3. **Update IP address** in examples to your device
4. **Run `dart test_simplified_rpc.dart`** to test
5. **Run `flutter run`** for the full app

The controller is **production-ready** and perfect for controlling your Shelly devices with minimal complexity and maximum performance! 🚀