// Copyright (c) 2025 Kivo Motion Team.
// All rights reserved.
// Proprietary and confidential.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../global_data.dart';
import '../widgets/custom_nav_bar.dart';

// ── BLE UUIDs (Kivo device) ────────────────────────────────────────────────
const _kLiveServiceUuid = '0000ff00-0000-1000-8000-00805f9b34fb';
const _kLiveCharUuid    = '0000ff01-0000-1000-8000-00805f9b34fb';
const _kDeviceName      = 'ESP_GATTS_DEMO'; // adjust if needed

// ── Chart window (max data points visible) ────────────────────────────────
const _kMaxPoints = 80;

// ── Design tokens ─────────────────────────────────────────────────────────
const _kBlue   = Color(0xFF4A90E2);
const _kGreen  = Color(0xFF34D399);
const _kOrange = Color(0xFFFB923C);
const _kRed    = Color(0xFFEF4444);
const _kPurple = Color(0xFFA78BFA);
const _kBg     = Color(0xFFF9FAFB);
const _kCard   = Colors.white;
const _kBorder = Color(0xFFE5E7EB);
const _kDark   = Color(0xFF1F2937);
const _kMuted  = Color(0xFF9CA3AF);

// ─────────────────────────────────────────────────────────────────────────
// Data model
// ─────────────────────────────────────────────────────────────────────────

class _LivePoint {
  final double t; // seconds since start
  final double value;
  _LivePoint(this.t, this.value);
}

// ─────────────────────────────────────────────────────────────────────────
// Entry widget
// ─────────────────────────────────────────────────────────────────────────

class LiveDataPage extends StatefulWidget {
  const LiveDataPage({super.key});

  @override
  State<LiveDataPage> createState() => _LiveDataPageState();
}

class _LiveDataPageState extends State<LiveDataPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  // ── BLE state ────────────────────────────────────────────────────────────
  final _ble = FlutterReactiveBle();
  StreamSubscription<DiscoveredDevice>? _scanSub;
  StreamSubscription<ConnectionStateUpdate>? _connSub;
  StreamSubscription<List<int>>? _notifySub;

  DiscoveredDevice? _device;
  bool _scanning  = false;
  bool _connected = false;

  // ── Live metrics ─────────────────────────────────────────────────────────
  double _vel = 0, _acc = 0, _gx = 0, _gy = 0, _gz = 0;
  double _elapsed = 0;
  DateTime? _startTime;

  // ── Chart series data ─────────────────────────────────────────────────────
  final List<_LivePoint> _velPts = [];
  final List<_LivePoint> _accPts = [];
  final List<_LivePoint> _gxPts  = [];
  final List<_LivePoint> _gyPts  = [];
  final List<_LivePoint> _gzPts  = [];

  // Syncfusion series controllers for updateDataSource()
  ChartSeriesController? _velCtrl, _accCtrl;
  ChartSeriesController? _gxCtrl, _gyCtrl, _gzCtrl;

  // ── Demo timer (when no BLE data) ─────────────────────────────────────────
  Timer? _demoTimer;
  bool _demoMode = false;

  // ── 3-D wireframe orientation (from gyro) ────────────────────────────────
  double _rotX = 0, _rotY = 0, _rotZ = 0; // cumulative radians
  Timer? _spinTimer; // auto-spin when no device

  // ─────────────────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _startTime = DateTime.now();
    _startDemoMode(); // fallback until BLE connects
    _startScan();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _scanSub?.cancel();
    _connSub?.cancel();
    _notifySub?.cancel();
    _demoTimer?.cancel();
    _spinTimer?.cancel();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Demo / auto-spin
  // ─────────────────────────────────────────────────────────────────────────

  void _startDemoMode() {
    _demoMode = true;
    double t = 0;
    _demoTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      t += 0.1;
      final vel = 5 + 4 * math.sin(t * 0.8) + math.Random().nextDouble();
      final acc = 2 * math.cos(t * 1.2);
      final gx  = math.sin(t * 0.5) * 0.3;
      final gy  = math.cos(t * 0.7) * 0.2;
      final gz  = math.sin(t * 0.3) * 0.15;
      _applyPacket(vel: vel, acc: acc, gx: gx, gy: gy, gz: gz);
    });

    // Auto-spin on X axis when no device
    _spinTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!_connected) {
        setState(() => _rotX += 0.015);
      }
    });
  }

  void _stopDemoMode() {
    _demoMode = false;
    _demoTimer?.cancel();
    _spinTimer?.cancel();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BLE
  // ─────────────────────────────────────────────────────────────────────────

  void _startScan() {
    setState(() => _scanning = true);
    _scanSub = _ble
        .scanForDevices(withServices: [], scanMode: ScanMode.lowLatency)
        .listen((device) {
      if (device.name == _kDeviceName && _device == null) {
        _device = device;
        _scanSub?.cancel();
        setState(() => _scanning = false);
        _connect(device);
      }
    }, onDone: () => setState(() => _scanning = false));
  }

  void _connect(DiscoveredDevice device) {
    _connSub = _ble.connectToDevice(id: device.id).listen((state) async {
      if (state.connectionState == DeviceConnectionState.connected) {
        setState(() => _connected = true);
        _stopDemoMode();
        _subscribeToCharacteristic(device);
      } else if (state.connectionState == DeviceConnectionState.disconnected) {
        setState(() { _connected = false; _device = null; });
        _startDemoMode();
        _startScan();
      }
    });
  }

  void _subscribeToCharacteristic(DiscoveredDevice device) {
    final char = QualifiedCharacteristic(
      serviceId: Uuid.parse(_kLiveServiceUuid),
      characteristicId: Uuid.parse(_kLiveCharUuid),
      deviceId: device.id,
    );
    _notifySub = _ble.subscribeToCharacteristic(char).listen((bytes) {
      try {
        final json = jsonDecode(String.fromCharCodes(bytes)) as Map<String, dynamic>;
        _applyPacket(
          vel: (json['vel'] as num?)?.toDouble() ?? 0,
          acc: (json['acc'] as num?)?.toDouble() ?? 0,
          gx:  (json['gx']  as num?)?.toDouble() ?? 0,
          gy:  (json['gy']  as num?)?.toDouble() ?? 0,
          gz:  (json['gz']  as num?)?.toDouble() ?? 0,
        );
      } catch (_) {}
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Data ingestion
  // ─────────────────────────────────────────────────────────────────────────

  void _applyPacket({
    required double vel,
    required double acc,
    required double gx,
    required double gy,
    required double gz,
  }) {
    final t = DateTime.now().difference(_startTime!).inMilliseconds / 1000.0;

    void push(List<_LivePoint> list, double v, ChartSeriesController? ctrl) {
      list.add(_LivePoint(t, v));
      if (list.length > _kMaxPoints) {
        list.removeAt(0);
        ctrl?.updateDataSource(
          addedDataIndexes: [list.length - 1],
          removedDataIndexes: [0],
        );
      } else {
        ctrl?.updateDataSource(addedDataIndexes: [list.length - 1]);
      }
    }

    setState(() {
      _vel = vel; _acc = acc; _gx = gx; _gy = gy; _gz = gz;
      _elapsed = t;
    });

    push(_velPts, vel, _velCtrl);
    push(_accPts, acc, _accCtrl);
    push(_gxPts, gx, _gxCtrl);
    push(_gyPts, gy, _gyCtrl);
    push(_gzPts, gz, _gzCtrl);

    // Integrate gyro → orientation (dt ≈ 0.1 s demo, ~20 ms real)
    const dt = 0.05;
    setState(() {
      _rotX += gx * dt;
      _rotY += gy * dt;
      _rotZ += gz * dt;
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    final w = MediaQuery.of(context).size.width;

    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : _kBg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            wirePanel(
              width: kIsWeb ? w * 0.6 : w,
              border: Border.all(color: Colors.transparent, width: 0),
              child: Column(
                children: [
                  _buildHeader(w),
                  _buildStatusBar(),
                  _buildTabBar(),
                  Expanded(
                    child: TabBarView(
                      controller: _tabCtrl,
                      children: [
                        _LiveTab(
                          vel: _vel, acc: _acc,
                          velPts: _velPts, accPts: _accPts,
                          onVelCtrl: (c) => _velCtrl = c,
                          onAccCtrl: (c) => _accCtrl = c,
                          elapsed: _elapsed,
                          demoMode: _demoMode,
                        ),
                        _SensorTab(
                          gx: _gx, gy: _gy, gz: _gz,
                          gxPts: _gxPts, gyPts: _gyPts, gzPts: _gzPts,
                          onGxCtrl: (c) => _gxCtrl = c,
                          onGyCtrl: (c) => _gyCtrl = c,
                          onGzCtrl: (c) => _gzCtrl = c,
                          rotX: _rotX, rotY: _rotY, rotZ: _rotZ,
                          demoMode: _demoMode,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: h * 0.12), // nav bar clearance
                ],
              )
            ),

            // ── Nav bar ──────────────────────────────────────────────────
            Positioned(
              left: 0, bottom: 10, right: 24,
              child: CustomNavBar(selectedIndex: 3),
            ),
          ],
        ),
      ),
    );
  }

  // ── Top header ─────────────────────────────────────────────────────────

  Widget _buildHeader(double w) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Live Data',
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: _kDark)),
              Text(
                _demoMode ? 'Demo mode — searching for device…' : 'Connected to $_kDeviceName',
                style: TextStyle(
                    fontSize: 12,
                    color: _demoMode ? _kOrange : _kGreen),
              ),
            ],
          ),
          const Spacer(),
          if (_scanning)
            const SizedBox(
              width: 18, height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: _kBlue),
            )
          else
            GestureDetector(
              onTap: _connected ? null : () {
                _device = null;
                _startScan();
              },
              child: Icon(
                _connected ? Icons.bluetooth_connected : Icons.bluetooth_searching,
                color: _connected ? _kGreen : _kBlue,
                size: 26,
              ),
            ),
        ],
      ),
    );
  }

  // ── Status bar ──────────────────────────────────────────────────────────

  Widget _buildStatusBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          _statusChip(
            icon: Icons.circle,
            color: _connected ? _kGreen : _kOrange,
            label: _connected ? 'Live' : 'Demo',
          ),
          const SizedBox(width: 8),
          _statusChip(
            icon: Icons.timer_outlined,
            color: _kMuted,
            label: '${_elapsed.toStringAsFixed(1)}s',
          ),
        ],
      ),
    );
  }

  Widget _statusChip({required IconData icon, required Color color, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 10, color: color),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  // ── Tab bar ─────────────────────────────────────────────────────────────

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: TabBar(
        controller: _tabCtrl,
        indicator: BoxDecoration(
          color: _kBlue,
          borderRadius: BorderRadius.circular(10),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: Colors.white,
        unselectedLabelColor: _kMuted,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        dividerColor: Colors.transparent,
        padding: const EdgeInsets.all(4),
        tabs: const [
          Tab(text: 'Training Data'),
          Tab(text: 'Sensor Test'),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Tab 1: Training Data (velocity + acceleration live graphs)
// ─────────────────────────────────────────────────────────────────────────

class _LiveTab extends StatelessWidget {
  const _LiveTab({
    required this.vel,
    required this.acc,
    required this.velPts,
    required this.accPts,
    required this.onVelCtrl,
    required this.onAccCtrl,
    required this.elapsed,
    required this.demoMode,
  });

  final double vel, acc, elapsed;
  final List<_LivePoint> velPts, accPts;
  final void Function(ChartSeriesController) onVelCtrl;
  final void Function(ChartSeriesController) onAccCtrl;
  final bool demoMode;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Big metric tiles ───────────────────────────────────────────
          Row(children: [
            Expanded(child: _MetricTile(
              label: 'Velocity',
              value: vel.toStringAsFixed(2),
              unit: 'km/h',
              color: _kBlue,
              icon: Icons.speed,
            )),
            const SizedBox(width: 10),
            Expanded(child: _MetricTile(
              label: 'Acceleration',
              value: acc.toStringAsFixed(2),
              unit: 'm/s²',
              color: _kOrange,
              icon: Icons.trending_up,
            )),
          ]),
          const SizedBox(height: 14),

          // ── Velocity chart ─────────────────────────────────────────────
          SmallCenteredPanel(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _chartTitle('Velocity', 'km/h', _kBlue),
                const SizedBox(height: 6),
                SizedBox(
                  height: 160,
                  child: velPts.isEmpty
                      ? _placeholder()
                      : SfCartesianChart(
                          margin: EdgeInsets.zero,
                          plotAreaBorderWidth: 0,
                          primaryXAxis: NumericAxis(
                            isVisible: true,
                            axisLine: const AxisLine(width: 0),
                            majorGridLines: const MajorGridLines(width: 0),
                            labelStyle: const TextStyle(fontSize: 9, color: _kMuted),
                            title: AxisTitle(text: 's', textStyle: const TextStyle(fontSize: 9, color: _kMuted)),
                          ),
                          primaryYAxis: NumericAxis(
                            labelStyle: const TextStyle(fontSize: 9, color: _kMuted),
                            axisLine: const AxisLine(width: 0),
                            majorGridLines: const MajorGridLines(
                              width: 0.5,
                              color: _kBorder,
                              dashArray: [4, 4],
                            ),
                          ),
                          series: [
                            LineSeries<_LivePoint, double>(
                              dataSource: velPts,
                              xValueMapper: (p, _) => p.t,
                              yValueMapper: (p, _) => p.value,
                              color: _kBlue,
                              width: 2,
                              animationDuration: 0,
                              onRendererCreated: onVelCtrl,
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ── Acceleration chart ─────────────────────────────────────────
          SmallCenteredPanel(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _chartTitle('Acceleration', 'm/s²', _kOrange),
                const SizedBox(height: 6),
                SizedBox(
                  height: 160,
                  child: accPts.isEmpty
                      ? _placeholder()
                      : SfCartesianChart(
                          margin: EdgeInsets.zero,
                          plotAreaBorderWidth: 0,
                          primaryXAxis: NumericAxis(
                            isVisible: true,
                            axisLine: const AxisLine(width: 0),
                            majorGridLines: const MajorGridLines(width: 0),
                            labelStyle: const TextStyle(fontSize: 9, color: _kMuted),
                            title: AxisTitle(text: 's', textStyle: const TextStyle(fontSize: 9, color: _kMuted)),
                          ),
                          primaryYAxis: NumericAxis(
                            labelStyle: const TextStyle(fontSize: 9, color: _kMuted),
                            axisLine: const AxisLine(width: 0),
                            majorGridLines: const MajorGridLines(
                              width: 0.5,
                              color: _kBorder,
                              dashArray: [4, 4],
                            ),
                          ),
                          series: [
                            LineSeries<_LivePoint, double>(
                              dataSource: accPts,
                              xValueMapper: (p, _) => p.t,
                              yValueMapper: (p, _) => p.value,
                              color: _kOrange,
                              width: 2,
                              animationDuration: 0,
                              onRendererCreated: onAccCtrl,
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),

          if (demoMode) ...[
            const SizedBox(height: 12),
            _DemoBanner(),
          ],
        ],
      ),
    );
  }

  Widget _chartTitle(String title, String unit, Color color) => Row(children: [
    Container(width: 3, height: 14, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 8),
    Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _kDark)),
    const SizedBox(width: 6),
    Text('($unit)', style: const TextStyle(fontSize: 11, color: _kMuted)),
  ]);

  Widget _placeholder() => const Center(
    child: Text('Waiting for data…', style: TextStyle(color: _kMuted, fontSize: 13)),
  );
}

// ─────────────────────────────────────────────────────────────────────────
// Tab 2: Sensor Test (gyro graphs + 3-D wireframe)
// ─────────────────────────────────────────────────────────────────────────

class _SensorTab extends StatelessWidget {
  const _SensorTab({
    required this.gx, required this.gy, required this.gz,
    required this.gxPts, required this.gyPts, required this.gzPts,
    required this.onGxCtrl, required this.onGyCtrl, required this.onGzCtrl,
    required this.rotX, required this.rotY, required this.rotZ,
    required this.demoMode,
  });

  final double gx, gy, gz;
  final double rotX, rotY, rotZ;
  final List<_LivePoint> gxPts, gyPts, gzPts;
  final void Function(ChartSeriesController) onGxCtrl;
  final void Function(ChartSeriesController) onGyCtrl;
  final void Function(ChartSeriesController) onGzCtrl;
  final bool demoMode;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Gyro value tiles ───────────────────────────────────────────
          Row(children: [
            Expanded(child: _MetricTile(label: 'Gx', value: gx.toStringAsFixed(3), unit: 'rad/s', color: _kBlue, icon: Icons.rotate_right)),
            const SizedBox(width: 8),
            Expanded(child: _MetricTile(label: 'Gy', value: gy.toStringAsFixed(3), unit: 'rad/s', color: _kGreen, icon: Icons.rotate_90_degrees_ccw)),
            const SizedBox(width: 8),
            Expanded(child: _MetricTile(label: 'Gz', value: gz.toStringAsFixed(3), unit: 'rad/s', color: _kPurple, icon: Icons.threesixty)),
          ]),
          const SizedBox(height: 14),

          // ── 3-D wireframe ──────────────────────────────────────────────
          SmallCenteredPanel(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Text('Device Orientation', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _kDark)),
                  const SizedBox(width: 8),
                  if (demoMode)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: _kOrange.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('auto-spin', style: TextStyle(fontSize: 10, color: _kOrange, fontWeight: FontWeight.w600)),
                    ),
                ]),
                const SizedBox(height: 8),
                SizedBox(
                  height: 200,
                  child: _WireframeBox(rotX: rotX, rotY: rotY, rotZ: rotZ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ── Combined gyro chart ────────────────────────────────────────
          SmallCenteredPanel(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Gyroscope (rad/s)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _kDark)),
                const SizedBox(height: 4),
                Row(children: [
                  _legend('Gx', _kBlue),
                  const SizedBox(width: 10),
                  _legend('Gy', _kGreen),
                  const SizedBox(width: 10),
                  _legend('Gz', _kPurple),
                ]),
                const SizedBox(height: 6),
                SizedBox(
                  height: 180,
                  child: gxPts.isEmpty
                      ? const Center(child: Text('Waiting for data…', style: TextStyle(color: _kMuted)))
                      : SfCartesianChart(
                          margin: EdgeInsets.zero,
                          plotAreaBorderWidth: 0,
                          primaryXAxis: NumericAxis(
                            axisLine: const AxisLine(width: 0),
                            majorGridLines: const MajorGridLines(width: 0),
                            labelStyle: const TextStyle(fontSize: 9, color: _kMuted),
                            title: AxisTitle(text: 's', textStyle: const TextStyle(fontSize: 9, color: _kMuted)),
                          ),
                          primaryYAxis: NumericAxis(
                            labelStyle: const TextStyle(fontSize: 9, color: _kMuted),
                            axisLine: const AxisLine(width: 0),
                            majorGridLines: const MajorGridLines(
                              width: 0.5, color: _kBorder, dashArray: [4, 4],
                            ),
                          ),
                          series: [
                            LineSeries<_LivePoint, double>(
                              dataSource: gxPts,
                              xValueMapper: (p, _) => p.t,
                              yValueMapper: (p, _) => p.value,
                              color: _kBlue, width: 1.5, animationDuration: 0,
                              onRendererCreated: onGxCtrl,
                            ),
                            LineSeries<_LivePoint, double>(
                              dataSource: gyPts,
                              xValueMapper: (p, _) => p.t,
                              yValueMapper: (p, _) => p.value,
                              color: _kGreen, width: 1.5, animationDuration: 0,
                              onRendererCreated: onGyCtrl,
                            ),
                            LineSeries<_LivePoint, double>(
                              dataSource: gzPts,
                              xValueMapper: (p, _) => p.t,
                              yValueMapper: (p, _) => p.value,
                              color: _kPurple, width: 1.5, animationDuration: 0,
                              onRendererCreated: onGzCtrl,
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),

          if (demoMode) ...[
            const SizedBox(height: 12),
            _DemoBanner(),
          ],
        ],
      ),
    );
  }

  Widget _legend(String label, Color color) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 14, height: 3, color: color),
    const SizedBox(width: 4),
    Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
  ]);
}

// ─────────────────────────────────────────────────────────────────────────
// 3-D wireframe box (custom painter)
// ─────────────────────────────────────────────────────────────────────────

class _WireframeBox extends StatelessWidget {
  const _WireframeBox({required this.rotX, required this.rotY, required this.rotZ});
  final double rotX, rotY, rotZ;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BoxPainter(rotX: rotX, rotY: rotY, rotZ: rotZ),
      child: const SizedBox.expand(),
    );
  }
}

class _BoxPainter extends CustomPainter {
  final double rotX, rotY, rotZ;
  _BoxPainter({required this.rotX, required this.rotY, required this.rotZ});

  // 8 vertices of a cuboid (w=1.8, h=0.6, d=0.9) — device-like proportions
  static const _verts = [
    [-0.9, -0.3, -0.45], [ 0.9, -0.3, -0.45],
    [ 0.9,  0.3, -0.45], [-0.9,  0.3, -0.45],
    [-0.9, -0.3,  0.45], [ 0.9, -0.3,  0.45],
    [ 0.9,  0.3,  0.45], [-0.9,  0.3,  0.45],
  ];

  // 12 edges connecting vertex pairs
  static const _edges = [
    [0,1],[1,2],[2,3],[3,0], // back face
    [4,5],[5,6],[6,7],[7,4], // front face
    [0,4],[1,5],[2,6],[3,7], // connecting edges
  ];

  List<double> _rotate(List<double> v) {
    // Rotate around X
    double y = v[1] * math.cos(rotX) - v[2] * math.sin(rotX);
    double z = v[1] * math.sin(rotX) + v[2] * math.cos(rotX);
    double x = v[0];
    // Rotate around Y
    double x2 = x * math.cos(rotY) + z * math.sin(rotY);
    double z2 = -x * math.sin(rotY) + z * math.cos(rotY);
    double y2 = y;
    // Rotate around Z
    double x3 = x2 * math.cos(rotZ) - y2 * math.sin(rotZ);
    double y3 = x2 * math.sin(rotZ) + y2 * math.cos(rotZ);
    double z3 = z2;
    return [x3, y3, z3];
  }

  Offset _project(List<double> v, Offset center, double scale) {
    // Simple perspective
    final fov = 3.5;
    final pz = v[2] + fov;
    final px = (v[0] / pz) * scale + center.dx;
    final py = (v[1] / pz) * scale + center.dy;
    return Offset(px, py);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final scale = kIsWeb ? size.width * 0.4 : size.height * 0.8;

    final projected = _verts
        .map((v) => _project(_rotate(v.toList()), center, scale))
        .toList();

    // Draw faces with slight fill for depth
    final facePaint = Paint()
      ..color = _kBlue.withValues(alpha: 0.07)
      ..style = PaintingStyle.fill;

    // Draw faces (front and back)
    final faces = [
      [0,1,2,3], // back
      [4,5,6,7], // front
      [0,1,5,4], // bottom
      [2,3,7,6], // top
      [0,3,7,4], // left
      [1,2,6,5], // right
    ];

    for (final face in faces) {
      final path = Path()
        ..moveTo(projected[face[0]].dx, projected[face[0]].dy);
      for (int i = 1; i < face.length; i++) {
        path.lineTo(projected[face[i]].dx, projected[face[i]].dy);
      }
      path.close();
      canvas.drawPath(path, facePaint);
    }

    // Draw edges
    final edgePaint = Paint()
      ..color = _kBlue
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;

    for (final edge in _edges) {
      canvas.drawLine(projected[edge[0]], projected[edge[1]], edgePaint);
    }

    // Draw axis indicator arrows
    _drawAxis(canvas, center, scale, [1,0,0], _kRed,    'X');
    _drawAxis(canvas, center, scale, [0,1,0], _kGreen,  'Y');
    _drawAxis(canvas, center, scale, [0,0,1], _kPurple, 'Z');
  }

  void _drawAxis(Canvas canvas, Offset center, double scale,
      List<double> dir, Color color, String label) {
    final rotated = _rotate(dir.map((e) => e * 0.5).toList());
    final end = _project(rotated, center, scale);
    final origin = _project([0.0, 0.0, 0.0], center, scale);

    canvas.drawLine(origin, end,
        Paint()..color = color..strokeWidth = 2..style = PaintingStyle.stroke);

    final tp = TextPainter(
      text: TextSpan(text: label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, end + const Offset(3, -6));
  }

  @override
  bool shouldRepaint(_BoxPainter old) =>
      old.rotX != rotX || old.rotY != rotY || old.rotZ != rotZ;
}

// ─────────────────────────────────────────────────────────────────────────
// Shared UI helpers
// ─────────────────────────────────────────────────────────────────────────

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label, required this.value, required this.unit,
    required this.color, required this.icon,
  });
  final String label, value, unit;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SmallCenteredPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 6),
          Text(value,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: _kDark)),
          Text(unit, style: const TextStyle(fontSize: 10, color: _kMuted)),
        ],
      ),
    );
  }
}

class _DemoBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _kOrange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kOrange.withValues(alpha: 0.4)),
      ),
      child: Row(children: [
        const Icon(Icons.info_outline, size: 16, color: _kOrange),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'No device found — showing simulated data. Power on your Kivo device and tap the Bluetooth icon to connect.',
            style: TextStyle(fontSize: 12, color: _kOrange),
          ),
        ),
      ]),
    );
  }
}
