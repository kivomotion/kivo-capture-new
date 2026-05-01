// Copyright (c) 2025 Kivo Motion Team.
// All rights reserved.
//
// This file is part of the Kivo Motion project.  
// Unauthorized copying of this file, via any medium is strictly prohibited.  
// Proprietary and confidential.
//
// Written by Emmanuel Despi, 2025.
// Change Log - 
// 2025-15-05 Initial Project Creation

import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

class BleManager {
  final FlutterReactiveBle _ble = FlutterReactiveBle();

  // Stream of discovered devices
  Stream<DiscoveredDevice> scanForDevices({required String serviceUuid}) {
    return _ble.scanForDevices(withServices: [Uuid.parse(serviceUuid)]);
  }

  // Connect to a device
  Stream<ConnectionStateUpdate> connectToDevice(String deviceId) {
    return _ble.connectToDevice(id: deviceId);
  }

  // Write WiFi credentials to a characteristic
  Future<void> provisionWifi({
    required String deviceId,
    required String serviceUuid,
    required String characteristicUuid,
    required String ssid,
    required String password,
  }) async {
    final characteristic = QualifiedCharacteristic(
      serviceId: Uuid.parse(serviceUuid),
      characteristicId: Uuid.parse(characteristicUuid),
      deviceId: deviceId,
    );
    // Example: send credentials as JSON
    final data = '{"ssid":"$ssid","password":"$password"}';
    await _ble.writeCharacteristicWithResponse(
      characteristic,
      value: data.codeUnits,
    );
  }
}
