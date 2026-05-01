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

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter/cupertino.dart';
import '../global_data.dart';
import '../widgets/custom_nav_bar.dart';
import 'dart:async';
import 'dart:convert';

class ConnectionStatusPage extends StatefulWidget {
  const ConnectionStatusPage({Key? key}) : super(key: key);
  @override
  State<ConnectionStatusPage> createState() => _ConnectionStatusPageState();
}

class _ConnectionStatusPageState extends State<ConnectionStatusPage> {
  final flutterReactiveBle = FlutterReactiveBle();
  List<DiscoveredDevice> scanResults = [];
  DiscoveredDevice? connectedDevice;
  StreamSubscription<DiscoveredDevice>? scanSubscription;
  StreamSubscription<ConnectionStateUpdate>? connectionSubscription;
  StreamSubscription<List<int>>? _notifySub;
  bool isScanning = false;
  bool isConnecting = false;
  final targetService = "0000ff00-0000-1000-8000-00805f9b34fb";
  final targetChar = "0000ff01-0000-1000-8000-00805f9b34fb";
  final TextEditingController _sendController = TextEditingController();

  // Replace with your ESP32 service UUID
  final esp32ServiceUuid = Uuid.parse("0000ffff-0000-1000-8000-00805f9b34fb");

  final TextEditingController _wifiSsidController = TextEditingController();
  final TextEditingController _wifiPasswordController = TextEditingController();

  @override
  void initState() {
    super.initState();
  }

  void startScan() {
    setState(() { scanResults.clear(); isScanning = true; });
    scanSubscription = flutterReactiveBle
      .scanForDevices(withServices: [], scanMode: ScanMode.lowLatency)
      .listen((device) {
        debugPrint("Found device: ${device.name} (${device.id})");
        if (device.name == 'ESP_GATTS_DEMO' && !scanResults.any((d) => d.id == device.id)) {
          setState(() { scanResults.add(device); });
        }
      }, onDone: () { setState(() { isScanning = false; }); });
  }

  void stopScan() {
    scanSubscription?.cancel();
    setState(() { isScanning = false; });
  }

  void connectToDevice(DiscoveredDevice device) {
    setState(() { isConnecting = true; });
    connectionSubscription = flutterReactiveBle.connectToDevice(id: device.id).listen((event) async {
      if (event.connectionState == DeviceConnectionState.connected) {
        setState(() { connectedDevice = device; isConnecting = false; });
        // After connecting, check ESP32 internet status
        final characteristic = await _findCharacteristic(
          serviceUuid: targetService,
          charUuid: targetChar,
        );
        if (characteristic != null) {
          // Listen for one reply only
          StreamSubscription<List<int>>? tempSub;
          tempSub = flutterReactiveBle.subscribeToCharacteristic(characteristic).listen((data) async {
            final msg = utf8.decode(data, allowMalformed: true).trim();
            debugPrint('ESP32 isConnected reply: $msg');
            tempSub?.cancel();
            if (msg.toLowerCase() == 'false') {
              _showWifiDialog(context, characteristic);
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('ESP32 is already connected to the internet.')),
              );
            }
          });
          await Future.delayed(Duration(milliseconds: 500));
          await flutterReactiveBle.writeCharacteristicWithResponse(
            characteristic,
            value: utf8.encode('isConnected'),
          );
        }
      }
      if (event.connectionState == DeviceConnectionState.disconnected) {
        setState(() { connectedDevice = null; isConnecting = false; });
      }
    }, onError: (error) {
      setState(() { isConnecting = false; });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Connection error: ${error.toString()}')),
      );
    });
  }

  void _showWifiDialog(BuildContext context, QualifiedCharacteristic characteristic) {
    final TextEditingController ssidController = TextEditingController();
    final TextEditingController pwdController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text('Enter WiFi Credentials'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ssidController,
                decoration: InputDecoration(
                  labelText: 'WiFi SSID',
                  hintText: 'Enter WiFi SSID',
                ),
              ),
              SizedBox(height: 8),
              TextField(
                controller: pwdController,
                decoration: InputDecoration(
                  labelText: 'WiFi Password',
                  hintText: 'Enter WiFi password',
                ),
                obscureText: true,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final ssid = ssidController.text;
                final pwd = pwdController.text;
                if (ssid.isEmpty || pwd.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Enter WiFi SSID and password')),
                  );
                  return;
                }
                final wifiString = 'ssid:$ssid;pwd:$pwd';
                try {
                  await flutterReactiveBle.writeCharacteristicWithResponse(
                    characteristic,
                    value: wifiString.codeUnits,
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Sent WiFi credentials to ESP32')),
                  );
                  Navigator.of(ctx).pop();
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Send failed: $e')),
                  );
                }
              },
              child: Text('Send'),
            ),
          ],
        );
      },
    );
  }

  void disconnectDevice() {
    connectionSubscription?.cancel();
    setState(() { connectedDevice = null; });
  }

  Future<QualifiedCharacteristic?> _findCharacteristic({
    required String serviceUuid,
    required String charUuid,
  }) async {
    if (connectedDevice == null) return null;
    final services = await flutterReactiveBle.discoverServices(connectedDevice!.id);
    for (final s in services) {
      for (final c in s.characteristics) {
        if (s.serviceId.toString().toLowerCase() == serviceUuid.toLowerCase() &&
            c.characteristicId.toString().toLowerCase() == charUuid.toLowerCase()) {
          return QualifiedCharacteristic(
            serviceId: s.serviceId,
            characteristicId: c.characteristicId,
            deviceId: connectedDevice!.id,
          );
        }
      }
    }
    return null;
  }

  @override
  void dispose() {
    scanSubscription?.cancel();
    connectionSubscription?.cancel();
    _notifySub?.cancel();
    _sendController.dispose();
    _wifiSsidController.dispose();
    _wifiPasswordController.dispose();
    super.dispose();
  }

  void _subscribeAndShowDialog(QualifiedCharacteristic characteristic) {
    _notifySub?.cancel();
    _notifySub = flutterReactiveBle.subscribeToCharacteristic(characteristic).listen((data) async {
      final msg = utf8.decode(data, allowMalformed: true);
      final hex = data.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
      debugPrint('ESP32 reply -> String: '+msg+' | Hex: '+hex);
      _notifySub?.cancel();
      _notifySub = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.pageBackground,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                // ── Back button + title ──────────────────────────────
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: AppColors.gray1),
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Back',
                    ),
                    Text(
                      'Connections',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                        color: AppColors.gray1,
                      ),
                    ),
                  ],
                ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton(
                onPressed: isScanning ? null : startScan,
                child: Text('Start Scan'),
              ),
              SizedBox(width: 16),
              ElevatedButton(
                onPressed: isScanning ? stopScan : null,
                child: Text('Stop Scan'),
              ),
            ],
          ),
          Expanded(
            child: scanResults.isEmpty
              ? Center(child: Text('No devices found.'))
              : ListView.builder(
                  itemCount: scanResults.length,
                  itemBuilder: (context, index) {
                    final device = scanResults[index];
                    final isConnected = connectedDevice != null && connectedDevice!.id == device.id;
                    return StatefulBuilder(
                      builder: (context, setTileState) {
                        bool expanded = false;
                        return Column(
                          children: [
                            ListTile(
                              title: Text(device.name.isNotEmpty ? device.name : device.id),
                              subtitle: Text('RSSI: ${device.rssi}'),
                              trailing: CupertinoSwitch(
                                value: isConnected,
                                activeColor: CupertinoColors.activeGreen,
                                trackColor: const Color.fromARGB(255, 245, 50, 50),
                                thumbColor: const Color.fromARGB(255, 255, 255, 255),  
                                onChanged: (val) async {
                                  if (val) {
                                    connectToDevice(device);
                                  } else {
                                    disconnectDevice();
                                  }
                                  setTileState(() {});
                                },
                              ),
                              onTap: isConnected
                                ? () {
                                    expanded = !expanded;
                                    setTileState(() {});
                                  }
                                : null,
                            ),
                            if (isConnected)
                              SmallCenteredPanel(
                                child: Column(
                                  children: [
                                    Text('Connected to: '+(device.name.isNotEmpty ? device.name : device.id)),
                                    SizedBox(height: 16),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        TextField(
                                          controller: _wifiSsidController,
                                          decoration: InputDecoration(
                                            labelText: 'WiFi SSID',
                                            hintText: 'Enter WiFi SSID',
                                          ),
                                        ),
                                        SizedBox(height: 8),
                                        TextField(
                                          controller: _wifiPasswordController,
                                          decoration: InputDecoration(
                                            labelText: 'WiFi Password',
                                            hintText: 'Enter WiFi password',
                                          ),
                                          obscureText: true,
                                        ),
                                        SizedBox(height: 8),
                                        ElevatedButton(
                                          onPressed: () async {
                                            final ssid = _wifiSsidController.text;
                                            final pwd = _wifiPasswordController.text;
                                            if (ssid.isEmpty || pwd.isEmpty) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('Enter WiFi SSID and password')),
                                              );
                                              return;
                                            }
                                            final characteristic = await _findCharacteristic(
                                              serviceUuid: targetService,
                                              charUuid: targetChar,
                                            );
                                            if (characteristic == null) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('Characteristic not found. Verify ESP32 UUIDs and properties.')),
                                              );
                                              return;
                                            }
                                            final wifiString = 'ssid:$ssid;pwd:$pwd';
                                            try {
                                              _subscribeAndShowDialog(characteristic);
                                              await Future.delayed(Duration(milliseconds: 500));
                                              await flutterReactiveBle.writeCharacteristicWithResponse(
                                                characteristic,
                                                value: wifiString.codeUnits,
                                              );
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('Sent WiFi credentials to ESP32')),
                                              );
                                            } catch (e) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('Send failed: $e')),
                                              );
                                            }
                                          },
                                          child: Text('Send WiFi Credentials'),
                                        ),
                                        SizedBox(height: 16),
                                      ],
                                    ),
                                    FutureBuilder<List<DiscoveredService>>(
                                      future: flutterReactiveBle.discoverServices(device.id),
                                      builder: (context, snapshot) {
                                        if (snapshot.connectionState == ConnectionState.waiting) {
                                          return CircularProgressIndicator();
                                        }
                                        if (snapshot.hasError) {
                                          return Text('Error: ${snapshot.error}');
                                        }
                                        final services = snapshot.data ?? const <DiscoveredService>[];
                                        final target = services.where((s) => s.serviceId.toString().toLowerCase() == targetService.toLowerCase()).toList();
                                        if (target.isEmpty) {
                                          return Text('Target service not found: '+targetService);
                                        }
                                        final s = target.first;
                                        return ExpansionTile(
                                          title: Text('Target Service UUID: ${s.serviceId}'),
                                          subtitle: Text('Service ID (toString): ${s.serviceId.toString()}'),
                                          children: s.characteristics.map((c) {
                                            return ListTile(
                                              title: Text('Char UUID: ${c.characteristicId}'),
                                              subtitle: Text('Characteristic ID: ${c.characteristicId.toString()}'),
                                            );
                                          }).toList(),
                                        );
                                      },
                                    ),
                                    SizedBox(height: 12),
                                    ElevatedButton(
                                      onPressed: () async {
                                        final characteristic = await _findCharacteristic(
                                          serviceUuid: targetService,
                                          charUuid: targetChar,
                                        );
                                        if (characteristic == null) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Characteristic not found. Verify ESP32 UUIDs and properties.')),
                                          );
                                          final services = await flutterReactiveBle.discoverServices(device.id);
                                          for (final s in services) {
                                            debugPrint('Service: '+s.serviceId.toString());
                                            for (final c in s.characteristics) {
                                              debugPrint('  Char: '+c.characteristicId.toString());
                                            }
                                          }
                                          return;
                                        }
                                        try {
                                          _subscribeAndShowDialog(characteristic);
                                          await Future.delayed(Duration(milliseconds: 500));
                                          await flutterReactiveBle.writeCharacteristicWithResponse(
                                            characteristic,
                                            value: const [104, 101, 108, 108, 111],
                                          );
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Sent "hello" to ESP32')),
                                          );
                                        } catch (e) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Send failed: $e')),
                                          );
                                        }
                                      },
                                      child: Text('Send "hello" to ESP32'),
                                    ),
                                    SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _sendController,
                                            decoration: InputDecoration(
                                              labelText: 'Message to send',
                                              hintText: 'Type text to send to ESP32',
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: 12),
                                        ElevatedButton(
                                          onPressed: () async {
                                            final msg = _sendController.text;
                                            if (msg.isEmpty) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('Enter a message first')),
                                              );
                                              return;
                                            }
                                            final characteristic = await _findCharacteristic(
                                              serviceUuid: targetService,
                                              charUuid: targetChar,
                                            );
                                            if (characteristic == null) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('Characteristic not found. Verify ESP32 UUIDs and properties.')),
                                              );
                                              return;
                                            }
                                            try {
                                              _subscribeAndShowDialog(characteristic);
                                              await Future.delayed(Duration(milliseconds: 500));
                                              await flutterReactiveBle.writeCharacteristicWithResponse(
                                                characteristic,
                                                value: utf8.encode(msg),
                                              );
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('Sent: '+msg)),
                                              );
                                            } catch (e) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('Send failed: $e')),
                                              );
                                            }
                                          },
                                          child: Text('Send'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  },
                ),
          ),
        ],
      ),

            // ── Nav bar overlay ──────────────────────────────────────
            Positioned(
              left: kIsWeb ? 0 : 24,
              top: kIsWeb ? 0 : null,
              bottom: kIsWeb ? 0 : 10,
              right: kIsWeb ? null : 24,
              child: CustomNavBar(selectedIndex: 5),
            ),
          ],
        ),
      ),
    );
  }
}
