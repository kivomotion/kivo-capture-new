import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kivomotion/providers/providers.dart';
import 'package:kivomotion/widgets/kivo_logo.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../global_data.dart';
import 'dart:math';
import '../widgets/custom_nav_bar.dart';
import 'package:flutter/services.dart';
import 'vbt_demo_page.dart';

// ─── Enums ─────────────────────────────────────────────────────────────────────

enum _VbtViewMode { graph, target }

// ─── Local-only model (not persisted) ──────────────────────────────────────────

class _SetMeanData {
  final int set;
  final double mean;
  _SetMeanData(this.set, this.mean);
}

// ─── Painters ──────────────────────────────────────────────────────────────────

class _DottedLinePainter extends CustomPainter {
  final Color color;
  const _DottedLinePainter({this.color = Colors.white});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    const double dashW = 6, dashGap = 4;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + dashW, 0), paint);
      x += dashW + dashGap;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ─── Page ──────────────────────────────────────────────────────────────────────

class VbtPage extends ConsumerStatefulWidget {
  const VbtPage({super.key});

  @override
  ConsumerState<VbtPage> createState() => _VbtPageState();
}

class _VbtPageState extends ConsumerState<VbtPage> {

  // ── Controllers ──────────────────────────────────────────────────────────────
  final TextEditingController _weightController       = TextEditingController();
  final TextEditingController _minThresholdController = TextEditingController();

  // ── Constants ────────────────────────────────────────────────────────────────
  static const int _maxReps = 12;
  static const int _maxSets = 20;

  static const List<String> _exercises = [
    'Barbell Back Squat',
    'Barbell Bench Press',
    'Barbell Romanian Deadlift',
    'Barbell Push Press',
    'Hang Power Clean',
    'Barbell Deadlift',
    'Barbell Overhead Press',
    'Barbell Row',
  ];

  static const List<double> _velocityPool = [
    1.2, 1.3, 1.0, 0.95, 0.90, 0.85, 0.80, 0.75,
    0.90, 0.80, 1.40, 1.20, 1.50, 0.60, 1.20, 1.30,
  ];

  // ── Device / UI state ────────────────────────────────────────────────────────
  /// True when a sensor device is connected (wire to your BLE/device manager).
  bool _isDeviceConnected = false;

  /// Graph = bar / trend chart view, Target = large live velocity card.
  _VbtViewMode _viewMode = _VbtViewMode.target;

  // ── Athlete selection (coach / team only) ────────────────────────────────────
  Athlete? _selectedAthlete;

  // ── Live session state ────────────────────────────────────────────────────────
  final Random _random          = Random();
  String?      _selectedExercise;
  double       _minThreshold    = 0.80;
  int          _setCounter      = 0;
  int          _repCounter      = 0;
  bool         _isViewingHistory = false;
  bool         _groupMode        = false;

  List<RepVelocityData>       _currentRepData = [];
  final List<RepVelocityData> _allReps        = [];
  final List<double>           _setMeans       = [];

  final List<ExerciseSnapshot> _sessionExercises = [];

  // ── History ───────────────────────────────────────────────────────────────────
  VbtSessionEntry?            _viewingEntry;
  int                       _viewingExerciseIndex = 0;

  // ── Computed getters ──────────────────────────────────────────────────────────

  bool get _isCoachOrTeam {
    final userType = ref.read(userProfileProvider).userType;
    return userType == 'coach' || userType == 'team';
  }

  /// Returns the first name of the athlete with [id], falling back to the raw
  /// id string if the roster hasn't loaded yet, or '—' if id is null.
  String _athleteNameFor(String? id, {bool firstNameOnly = true}) {
    if (id == null || id.isEmpty) return '—';
    final athletes = ref.read(athleteRosterProvider).athletes;
    final match = athletes.where((a) => a.id == id).firstOrNull;
    if (match == null) return id;
    if (!firstNameOnly) return match.name;
    return match.name.split(' ').first;
  }

  List<RepVelocityData> get _displayReps {
    if (_isViewingHistory && _viewingEntry != null) {
      return _viewingEntry!.exercises[_viewingExerciseIndex].reps;
    }
    return [..._allReps, ..._currentRepData];
  }

  List<double> get _displayMeans {
    if (_isViewingHistory && _viewingEntry != null) {
      return _viewingEntry!.exercises[_viewingExerciseIndex].setMeans;
    }
    return _setMeans;
  }

  double get _displayThreshold {
    if (_isViewingHistory && _viewingEntry != null) {
      return _viewingEntry!.exercises[_viewingExerciseIndex].minThreshold;
    }
    return _minThreshold;
  }

  String get _chartTitle {
    if (_isViewingHistory && _viewingEntry != null) {
      final snap = _viewingEntry!.exercises[_viewingExerciseIndex];
      final athletePart = snap.athleteId != null
          ? ' · ${_athleteNameFor(snap.athleteId, firstNameOnly: true)}'
          : '';
      return '${snap.exercise}$athletePart — Velocity per Rep';
    }
    if (_selectedExercise != null) {
      final athletePart = (_isCoachOrTeam && _selectedAthlete != null)
          ? ' · ${_selectedAthlete!.name.split(' ').first}'
          : '';
      return '$_selectedExercise$athletePart — Velocity per Rep';
    }
    return 'Select an exercise to begin';
  }

  double get _liveMean => _currentRepData.isEmpty
      ? 0
      : _currentRepData.map((d) => d.velocity).reduce((a, b) => a + b) /
            _currentRepData.length;

  double get _lastRepVelocity =>
      _currentRepData.isNotEmpty ? _currentRepData.last.velocity : 0.0;

  double get _parsedWeight => double.tryParse(_weightController.text) ?? 0.0;

  // ─────────────────────────────────────────────────────────────────────────────
  // Lifecycle
  // ─────────────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _weightController.dispose();
    _minThresholdController.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────────────────────────

  void _parseThreshold() {
    final v = double.tryParse(_minThresholdController.text);
    if (v != null && v > 0) setState(() => _minThreshold = v);
  }

  /// Composite key used to uniquely identify a snapshot slot.
  /// For athletes: (exercise, athleteId). For individuals: (exercise, null).
  bool _snapMatches(ExerciseSnapshot e) {
    if (e.exercise != _selectedExercise) return false;
    final currentId = _isCoachOrTeam ? _selectedAthlete?.id : null;
    return e.athleteId == currentId;
  }

  void _snapshotCurrentExercise() {
    if (_selectedExercise == null) return;
    final reps = [..._allReps, ..._currentRepData];
    if (reps.isEmpty) return;

    final means = [
      ..._setMeans,
      if (_currentRepData.isNotEmpty) _liveMean,
    ];

    final snap = ExerciseSnapshot(
      exercise:     _selectedExercise!,
      minThreshold: _minThreshold,
      weight:       _parsedWeight,
      reps:         List<RepVelocityData>.from(reps),
      setMeans:     List<double>.from(means),
      athleteId:    _isCoachOrTeam ? _selectedAthlete?.id : null,
    );

    // Key is (exercise + athleteId) so the same exercise under different
    // athletes gets its own independent slot in _sessionExercises.
    final existing = _sessionExercises.indexWhere(_snapMatches);
    if (existing >= 0) {
      _sessionExercises[existing] = snap;
    } else {
      _sessionExercises.add(snap);
    }
  }

  void _restoreExerciseSnapshot(ExerciseSnapshot snap) {
    _snapshotCurrentExercise();

    setState(() {
      _selectedExercise = snap.exercise;
      _weightController.text =
          snap.weight > 0 ? snap.weight.toStringAsFixed(0) : '';
      _minThreshold = snap.minThreshold;
      _minThresholdController.text = snap.minThreshold.toStringAsFixed(2);

      _allReps.clear();
      _currentRepData = [];
      _setMeans.clear();

      final sets = snap.reps.map((r) => r.setIndex).toSet().toList()..sort();

      if (sets.isNotEmpty) {
        final lastSet = sets.last;
        for (final r in snap.reps) {
          if (r.setIndex < lastSet) {
            _allReps.add(r);
          } else {
            _currentRepData.add(r);
          }
        }
        _setMeans.addAll(
          snap.setMeans.length > 1
              ? snap.setMeans.sublist(0, snap.setMeans.length - 1)
              : [],
        );
        _setCounter = sets.length - 1;
        _repCounter = _currentRepData.length;
      }

      // Restore athlete if coach/team.
      if (_isCoachOrTeam && snap.athleteId != null) {
        final roster = ref.read(athleteRosterProvider).athletes;
        _selectedAthlete = roster.where((a) => a.id == snap.athleteId).firstOrNull
            ?? (snap.athleteId!.isNotEmpty
                ? Athlete(id: snap.athleteId!, name: snap.athleteId!)
                : null);
      }
    });
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Session actions
  // ─────────────────────────────────────────────────────────────────────────────

  void _addRep() {
    if (_repCounter >= _maxReps || _isViewingHistory) return;
    final v     = _velocityPool[_random.nextInt(_velocityPool.length)];
    final label = 'S${_setCounter + 1}R${_repCounter + 1}';
    setState(() {
      _repCounter++;
      _currentRepData.add(RepVelocityData(label: label, velocity: v, setIndex: _setCounter + 1));
    });
  }

  void _removeRep() {
    if (_repCounter == 0 || _isViewingHistory) return;
    setState(() {
      _repCounter--;
      _currentRepData.removeLast();
    });
  }

  void _nextSet() {
    if (_currentRepData.isEmpty || _setCounter >= _maxSets || _isViewingHistory) return;
    setState(() {
      _setMeans.add(_liveMean);
      _allReps.addAll(_currentRepData);
      _setCounter++;
      _repCounter     = 0;
      _currentRepData = [];
    });
  }

  void _removeSet() {
    if (_setCounter == 0 || _isViewingHistory) return;
    setState(() {
      _setCounter--;
      if (_setMeans.isNotEmpty) _setMeans.removeLast();
      _allReps.removeWhere((r) => r.setIndex == _setCounter + 1);
    });
  }

  void _endSession() {
    _snapshotCurrentExercise();
    if (_sessionExercises.isEmpty) {
      _resetLiveState();
      return;
    }
    final entry = VbtSessionEntry(
      date:      DateTime.now().toIso8601String(),
      exercises: List<ExerciseSnapshot>.from(_sessionExercises),
    );
    ref.read(vbtHistoryProvider.notifier).addSession(entry);
    setState(() {
      _sessionExercises.clear();
    });
    _resetLiveState();
  }

  void _resetLiveState() {
    setState(() {
      _selectedExercise = null;
      _setCounter       = 0;
      _repCounter       = 0;
      _currentRepData   = [];
      _allReps.clear();
      _setMeans.clear();
      _isViewingHistory = false;
      _viewingEntry     = null;
      _weightController.clear();
      _minThresholdController.clear();
    });
  }

  void _onExerciseChanged(String? value) {
    if (value == null) return;
    _snapshotCurrentExercise();
    // Look up by (exercise + current athlete) so switching exercise while on
    // a different athlete correctly restores that athlete's data for the exercise.
    final currentAthleteId = _isCoachOrTeam ? _selectedAthlete?.id : null;
    final existing = _sessionExercises.where((e) =>
        e.exercise == value && e.athleteId == currentAthleteId).firstOrNull;
    if (existing != null) {
      _restoreExerciseSnapshot(existing);
    } else {
      setState(() {
        _selectedExercise = value;
        _setCounter       = 0;
        _repCounter       = 0;
        _currentRepData   = [];
        _allReps.clear();
        _setMeans.clear();
        _isViewingHistory = false;
        _viewingEntry     = null;
      });
    }
  }

  /// Called when the coach taps a different athlete in the picker.
  /// 1. Saves whatever is in-progress under the OLD athlete.
  /// 2. Switches athlete.
  /// 3. Restores any existing snapshot for (currentExercise + newAthlete),
  ///    or clears the live state so the coach starts fresh for that athlete.
  void _onAthleteChanged(Athlete newAthlete) {
    if (newAthlete.id == _selectedAthlete?.id) return; // no-op

    // Save in-progress work under the OLD athlete before switching
    _snapshotCurrentExercise();

    // Now switch athlete
    setState(() => _selectedAthlete = newAthlete);

    // Look for an existing snapshot for (same exercise, new athlete)
    final existing = _selectedExercise == null
        ? null
        : _sessionExercises.where((e) =>
            e.exercise == _selectedExercise && e.athleteId == newAthlete.id).firstOrNull;

    if (existing != null) {
      // Resume where we left off for this athlete on this exercise
      _restoreExerciseSnapshot(existing);
    } else {
      // Fresh start for this athlete / exercise combination
      setState(() {
        _setCounter     = 0;
        _repCounter     = 0;
        _currentRepData = [];
        _allReps.clear();
        _setMeans.clear();
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // History viewer
  // ─────────────────────────────────────────────────────────────────────────────

  void _exitHistoryView() {
    setState(() {
      _isViewingHistory     = false;
      _viewingEntry         = null;
      _viewingExerciseIndex = 0;
    });
  }

  void _showHistorySheet() {
    final history = ref.read(vbtHistoryProvider);
    if (history.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No session history yet.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.5,
              maxChildSize: 0.85,
              minChildSize: 0.3,
              builder: (_, scrollCtrl) {
                // Watch inside the sheet so it rebuilds on removals
                final sheetHistory = ref.watch(vbtHistoryProvider);
                return Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 10, bottom: 6),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.history_rounded, size: 20, color: Colors.blue),
                          const SizedBox(width: 8),
                          const Text(
                            'Session History',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.green.shade200),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.save_rounded, size: 11, color: Colors.green.shade600),
                                const SizedBox(width: 3),
                                Text(
                                  'Saved locally',
                                  style: TextStyle(fontSize: 10, color: Colors.green.shade700),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton.icon(
                            onPressed: () async {
                              final confirm = await showDialog<bool>(
                                context: sheetCtx,
                                builder: (dCtx) => AlertDialog(
                                  title: const Text('Clear All History'),
                                  content: const Text(
                                    'This will permanently delete all saved sessions.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(dCtx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(dCtx, true),
                                      child: const Text('Clear All',
                                          style: TextStyle(color: Colors.red)),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                await ref.read(vbtHistoryProvider.notifier).clearAll();
                                if (_isViewingHistory) {
                                  setState(() {
                                    _isViewingHistory = false;
                                    _viewingEntry     = null;
                                  });
                                }
                                if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                              }
                            },
                            icon: const Icon(Icons.delete_sweep_rounded, size: 14, color: Colors.red),
                            label: const Text('Clear all',
                                style: TextStyle(fontSize: 12, color: Colors.red)),
                            style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Row(
                        children: [
                          Icon(Icons.swipe_left_rounded, size: 13, color: Colors.black38),
                          SizedBox(width: 4),
                          Text('Swipe left to delete a session',
                              style: TextStyle(fontSize: 11, color: Colors.black38)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: sheetHistory.isEmpty
                          ? const Center(
                              child: Text('No sessions yet.',
                                  style: TextStyle(color: Colors.black38)),
                            )
                          : ListView.separated(
                              controller: scrollCtrl,
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              itemCount: sheetHistory.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1, indent: 16, endIndent: 16),
                              itemBuilder: (_, i) {
                                final idx   = sheetHistory.length - 1 - i;
                                final entry = sheetHistory[idx];
                                return Dismissible(
                                  key: ValueKey(entry.date),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 20),
                                    color: Colors.red.shade100,
                                    child: const Icon(Icons.delete_rounded, color: Colors.red),
                                  ),
                                  confirmDismiss: (_) async {
                                    return await showDialog<bool>(
                                      context: sheetCtx,
                                      builder: (dCtx) => AlertDialog(
                                        title: const Text('Delete Session'),
                                        content: const Text('Delete this session?'),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(dCtx, false),
                                            child: const Text('Cancel'),
                                          ),
                                          TextButton(
                                            onPressed: () => Navigator.pop(dCtx, true),
                                            child: const Text('Delete',
                                                style: TextStyle(color: Colors.red)),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                  onDismissed: (_) async {
                                    await ref.read(vbtHistoryProvider.notifier).removeAt(idx);
                                    setSheetState(() {});
                                  },
                                  child: _buildHistorySessionTile(entry),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildHistorySessionTile(VbtSessionEntry entry) {
    return ExpansionTile(
      leading: CircleAvatar(
        backgroundColor: Colors.blue.shade50,
        child: const Icon(Icons.sports_gymnastics_rounded, size: 18, color: Colors.blue),
      ),
      title: Text(
        _formatDate(entry.date),
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
      subtitle: Wrap(
        spacing: 6,
        children: [
          _chipLabel('${entry.exercises.length} exercises'),
          _chipLabel('${entry.totalSets} sets'),
          _chipLabel('${entry.totalReps} reps'),
        ],
      ),
      children: entry.exercises.map((snap) {
        return ListTile(
          contentPadding: const EdgeInsets.only(left: 24, right: 16),
          leading: const Icon(Icons.fitness_center_rounded, size: 16, color: Colors.blueGrey),
          title: Text(snap.exercise,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          subtitle: Wrap(
            spacing: 6,
            children: [
              _chipLabel('${snap.totalSets} sets'),
              _chipLabel('${snap.totalReps} reps'),
              _chipLabel('${snap.weight.toStringAsFixed(0)} kg'),
              _chipLabel('thr. ${snap.minThreshold.toStringAsFixed(2)} m/s'),
              if (snap.athleteId != null)
                _chipLabel(_athleteNameFor(snap.athleteId, firstNameOnly: false)),
            ],
          ),
          trailing: const Icon(Icons.chevron_right_rounded, color: Colors.black38, size: 16),
          onTap: () {
            final idx = entry.exercises.indexOf(snap);
            setState(() {
              _isViewingHistory     = true;
              _viewingEntry         = entry;
              _viewingExerciseIndex = idx;
            });
            Navigator.of(context).pop();
          },
        );
      }).toList(),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // In-session exercise table
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildSessionExerciseTable() {
    final List<ExerciseSnapshot> displayList = [];
    displayList.addAll(_sessionExercises);

    final liveReps = [..._allReps, ..._currentRepData];
    if (_selectedExercise != null && liveReps.isNotEmpty) {
      final currentAthleteId = _isCoachOrTeam ? _selectedAthlete?.id : null;
      // Only inject the live row if there is no snapshot already covering
      // this exact (exercise + athlete) combination.
      final alreadyInList = displayList.any((e) =>
          e.exercise == _selectedExercise && e.athleteId == currentAthleteId);
      if (!alreadyInList) {
        displayList.add(ExerciseSnapshot(
          exercise:     _selectedExercise!,
          minThreshold: _minThreshold,
          weight:       _parsedWeight,
          reps:         List<RepVelocityData>.from(liveReps),
          setMeans: [
            ..._setMeans,
            if (_currentRepData.isNotEmpty) _liveMean,
          ],
          athleteId: currentAthleteId,
        ));
      }
    }

    if (displayList.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.list_alt_rounded, size: 14, color: Colors.blueGrey),
              const SizedBox(width: 6),
              const Text(
                'This Session',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.blueGrey,
                ),
              ),
              const Spacer(),
              Text(
                '${displayList.length} exercise${displayList.length == 1 ? '' : 's'}',
                style: const TextStyle(fontSize: 11, color: Colors.black38),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(8),
                topRight: Radius.circular(8),
              ),
            ),
            child: _tableRow(
              isHeader: true,
              cells: _isCoachOrTeam
                  ? const ['Exercise', 'Athlete', 'Sets', 'Reps', 'kg']
                  : const ['Exercise', 'Sets', 'Reps', 'kg', 'thr.'],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade200),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
            ),
            child: Column(
              children: displayList.asMap().entries.map((entry) {
                final idx    = entry.key;
                final snap   = entry.value;
                final currentAthleteId = _isCoachOrTeam ? _selectedAthlete?.id : null;
                final isActive = snap.exercise == _selectedExercise
                    && snap.athleteId == currentAthleteId
                    && !_isViewingHistory;
                final isLast   = idx == displayList.length - 1;
                final athleteName = _athleteNameFor(snap.athleteId);

                return Column(
                  children: [
                    InkWell(
                      onTap: _isViewingHistory ? null : () => _restoreExerciseSnapshot(snap),
                      borderRadius: isLast
                          ? const BorderRadius.only(
                              bottomLeft: Radius.circular(8),
                              bottomRight: Radius.circular(8),
                            )
                          : BorderRadius.zero,
                      child: Container(
                        decoration: BoxDecoration(
                          color: isActive ? Colors.blue.shade50 : Colors.transparent,
                          borderRadius: isLast
                              ? const BorderRadius.only(
                                  bottomLeft: Radius.circular(8),
                                  bottomRight: Radius.circular(8),
                                )
                              : BorderRadius.zero,
                        ),
                        child: _tableRow(
                          isHeader: false,
                          isActive: isActive,
                          cells: _isCoachOrTeam
                              ? [
                                  snap.exercise,
                                  athleteName,
                                  snap.totalSets.toString(),
                                  snap.totalReps.toString(),
                                  snap.weight > 0 ? snap.weight.toStringAsFixed(0) : '—',
                                ]
                              : [
                                  snap.exercise,
                                  snap.totalSets.toString(),
                                  snap.totalReps.toString(),
                                  snap.weight > 0 ? snap.weight.toStringAsFixed(0) : '—',
                                  snap.minThreshold.toStringAsFixed(2),
                                ],
                        ),
                      ),
                    ),
                    if (!isLast)
                      Divider(height: 1, color: Colors.grey.shade200, indent: 8, endIndent: 8),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableRow({
    required bool isHeader,
    required List<String> cells,
    bool isActive = false,
  }) {
    final flexes = _isCoachOrTeam ? [4, 3, 2, 2, 2] : [5, 2, 2, 2, 3];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: cells.asMap().entries.map((entry) {
          final flex      = flexes[entry.key];
          final text      = entry.value;
          final isNameCol = entry.key == 0;

          return Expanded(
            flex: flex,
            child: Text(
              text,
              style: TextStyle(
                fontSize: isHeader ? 10 : 11,
                fontWeight: isHeader
                    ? FontWeight.bold
                    : isNameCol
                        ? FontWeight.w600
                        : FontWeight.normal,
                color: isHeader
                    ? Colors.black54
                    : isActive && isNameCol
                        ? Colors.blue
                        : Colors.black87,
                overflow: TextOverflow.ellipsis,
              ),
              maxLines: 2,
            ),
          );
        }).toList(),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // History viewing — exercise selector tabs
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildHistoryExerciseTabs() {
    if (_viewingEntry == null || _viewingEntry!.exercises.length <= 1) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemCount: _viewingEntry!.exercises.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final snap      = _viewingEntry!.exercises[i];
          final active    = i == _viewingExerciseIndex;
          final shortName = snap.exercise
              .replaceAll('Barbell ', '')
              .replaceAll('Hang ', '');

          return GestureDetector(
            onTap: () => setState(() => _viewingExerciseIndex = i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: active ? Colors.blue : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: active ? Colors.blue : Colors.grey.shade300,
                ),
              ),
              child: Text(
                shortName,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : Colors.black54,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────────────────────────

  String _formatDate(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    return '${dt.day.toString().padLeft(2, '0')}/'
        '${dt.month.toString().padLeft(2, '0')}/'
        '${dt.year}  '
        '${dt.hour.toString().padLeft(2, '0')}:'
        '${dt.minute.toString().padLeft(2, '0')}';
  }

  Widget _chipLabel(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(text, style: const TextStyle(fontSize: 10, color: Colors.blue)),
    );
  }

  InputDecoration _inputDecoration(String label, Color color) => InputDecoration(
        contentPadding: const EdgeInsets.all(0),
        labelText: label,
        enabledBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.transparent),
        ),
        focusedBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.transparent),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        filled: true,
        fillColor: color,
        labelStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
        floatingLabelAlignment: FloatingLabelAlignment.center,
        floatingLabelStyle: TextStyle(
          fontWeight: FontWeight.bold,
          color: label == 'Weight (kg)' ? Colors.blueGrey : Colors.black,
        ),
      );

  // ─────────────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            kIsWeb ? _buildWebView(context) : _buildMobileView(context),
          ],
        ),
      ),
    );
  }
  Widget _buildWebView(BuildContext context) {
    return wirePanel( 
    height: MediaQuery.of(context).size.height,
    child: Stack(
        children: [
          const VbtDemoPage(),
          // SingleChildScrollView(
          //   physics: const AlwaysScrollableScrollPhysics(),
          //   child: wirePanel(
          //     height: MediaQuery.of(context).size.height,
          //     width: MediaQuery.of(context).size.width * 0.65,
          //     child: Column(
          //       children: [
          //         KivoLogo(width: 50, height: 50),

          //         // ── Live Session Header ────────────────────────────────────────
          //         _buildLiveSessionHeader(),
          //         const SizedBox(height: 10),

          //         // ── History view banner ────────────────────────────────────────
          //         if (_isViewingHistory && _viewingEntry != null)
          //           _buildHistoryBanner(),

          //         // ── Athlete selector (coach/team only) ────────────────────────
          //         if (_isCoachOrTeam) ...[
          //           _buildAthleteSelector(),
          //           const SizedBox(height: 8),
          //         ],

          //         // ── Weight + Threshold inputs ──────────────────────────────────
          //         SmallCenteredPanel(
          //           height: 65,
          //           // boxShadow: BoxShadow(
          //           //   color: Colors.black.withOpacity(0.1),
          //           //   blurRadius: 3,
          //           //   offset: const Offset(0, 4),
          //           // ),
          //           child: Row(
          //             mainAxisAlignment: MainAxisAlignment.center,
          //             children: [
          //               Expanded(
          //                 child: TextField(
          //                   onTapOutside: (_) =>
          //                       FocusManager.instance.primaryFocus?.unfocus(),
          //                   inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          //                   enabled: !_isViewingHistory,
          //                   textAlign: TextAlign.center,
          //                   decoration: _inputDecoration('Weight (kg)', Colors.black),
          //                   style: const TextStyle(
          //                     color: Colors.white,
          //                     fontWeight: FontWeight.bold,
          //                     fontSize: 18,
          //                     textBaseline: TextBaseline.alphabetic,
          //                   ),
          //                   controller: _weightController,
          //                 ),
          //               ),
          //               const SizedBox(width: 12),
          //               Expanded(
          //                 child: TextField(
          //                   onTapOutside: (_) {
          //                     FocusManager.instance.primaryFocus?.unfocus();
          //                     _parseThreshold();
          //                   },
          //                   onSubmitted: (_) => _parseThreshold(),
          //                   onChanged: (_) => _parseThreshold(),
          //                   enabled: !_isViewingHistory,
          //                   inputFormatters: [
          //                     FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d*')),
          //                   ],
          //                   textAlign: TextAlign.center,
          //                   decoration: _inputDecoration('Min Threshold (m/s)', Colors.red),
          //                   controller: _minThresholdController,
          //                 ),
          //               ),
          //             ],
          //           ),
          //         ),
          //         const SizedBox(height: 8),

          //         // ── Exercise dropdown ──────────────────────────────────────────
          //         SmallCenteredPanel(
          //           child: IgnorePointer(
          //             ignoring: _isViewingHistory,
          //             child: Opacity(
          //               opacity: _isViewingHistory ? 0.5 : 1.0,
          //               child: DropdownButtonFormField<String>(
          //                 value: _selectedExercise,
          //                 isExpanded: true,
          //                 decoration: InputDecoration(
          //                   labelText: 'Select Exercise',
          //                   labelStyle: const TextStyle(
          //                     fontWeight: FontWeight.bold,
          //                     fontSize: 13,
          //                     color: Colors.black54,
          //                   ),
          //                   border: OutlineInputBorder(
          //                     borderRadius: BorderRadius.circular(8),
          //                     borderSide: BorderSide.none,
          //                   ),
          //                   enabledBorder: OutlineInputBorder(
          //                     borderRadius: BorderRadius.circular(8),
          //                     borderSide: BorderSide.none,
          //                   ),
          //                   focusedBorder: OutlineInputBorder(
          //                     borderRadius: BorderRadius.circular(8),
          //                     borderSide: const BorderSide(color: Colors.blue, width: 1.5),
          //                   ),
          //                   filled: true,
          //                   fillColor: Colors.transparent,
          //                   contentPadding:
          //                       const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          //                 ),
          //                 icon: const Icon(Icons.keyboard_arrow_down_rounded),
          //                 items: _exercises.map((ex) {
          //                   return DropdownMenuItem<String>(
          //                     value: ex,
          //                     child: Text(ex,
          //                         style: const TextStyle(
          //                             fontSize: 13, fontWeight: FontWeight.w600)),
          //                   );
          //                 }).toList(),
          //                 onChanged: _onExerciseChanged,
          //               ),
          //             ),
          //           ),
          //         ),
          //         const SizedBox(height: 8),

          //         // ── Main VBT panel ─────────────────────────────────────────────
          //         SmallCenteredPanel(
          //           child: Column(
          //             mainAxisAlignment: MainAxisAlignment.center,
          //             crossAxisAlignment: CrossAxisAlignment.stretch,
          //             children: [
          //               // Chart title
          //               Text(
          //                 _chartTitle,
          //                 style: const TextStyle(
          //                   fontWeight: FontWeight.bold,
          //                   fontSize: 13,
          //                 ),
          //                 textAlign: TextAlign.center,
          //               ),
          //               const SizedBox(height: 10),

          //               // Exercise tabs (history view only)
          //               if (_isViewingHistory) ...[
          //                 _buildHistoryExerciseTabs(),
          //                 const SizedBox(height: 8),
          //               ],

          //               // ── Graph / Target switcher content ───────────────────
          //               if (_viewMode == _VbtViewMode.graph) ...[
          //                 _buildSfBarChart(),
          //                 const SizedBox(height: 10),
          //                 _buildLegend(),
          //               ] else ...[
          //                 _buildTargetVelocityCard(),
          //                 const SizedBox(height: 10),
          //                 _buildLegend(),
          //               ],

          //               // Controls (hidden while viewing history)
          //               if (!_isViewingHistory) ...[
          //                 const SizedBox(height: 12),
          //                 _buildStatsRow(),
          //                 const SizedBox(height: 12),
          //                 _buildRepControls(),
          //                 const SizedBox(height: 8),
          //                 _buildSetControls(),
          //               ],

          //               // In-session exercise table
          //               if (!_isViewingHistory) _buildSessionExerciseTable(),

          //               // Group Mode toggle (coach/team only)
          //               if (_isCoachOrTeam && !_isViewingHistory) ...[
          //                 const SizedBox(height: 12),
          //                 _buildGroupModeToggle(),
          //               ],
          //             ],
          //           ),
          //         ),
          //         const SizedBox(height: 12),

          //         // ── Trend chart ────────────────────────────────────────────────
          //         if (_displayMeans.isNotEmpty) ...[
          //           SmallCenteredPanel(child: _buildMeanTrendChart()),
          //           const SizedBox(height: 12),
          //         ],

          //         const SizedBox(height: 80),

          //       ],
          //     ),
          //   ),
          // ),
          Positioned(
            left: 0,
            top: 0,
            child: CustomNavBar(selectedIndex: 4),
          ),
        ],
      )
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Mobile view
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildMobileView(BuildContext context) {
    final content = wirePanel(
      height: MediaQuery.of(context).size.height,
      padding: EdgeInsets.only(
        top: kIsWeb ? 0 : MediaQuery.of(context).size.height * 0.048,
      ),
      child: Stack(
        children: [
          SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: wirePanel(
              child: Column(
                children: [
                  KivoLogo(width: 50, height: 50),

                  // ── Live Session Header ────────────────────────────────────────
                  _buildLiveSessionHeader(),
                  const SizedBox(height: 10),

                  // ── History view banner ────────────────────────────────────────
                  if (_isViewingHistory && _viewingEntry != null)
                    _buildHistoryBanner(),

                  // ── Athlete selector (coach/team only) ────────────────────────
                  if (_isCoachOrTeam) ...[
                    _buildAthleteSelector(),
                    const SizedBox(height: 8),
                  ],

                  // ── Weight + Threshold inputs ──────────────────────────────────
                  SmallCenteredPanel(
                    height: 65,
                    // boxShadow: BoxShadow(
                    //   color: Colors.black.withOpacity(0.1),
                    //   blurRadius: 3,
                    //   offset: const Offset(0, 4),
                    // ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                          child: TextField(
                            onTapOutside: (_) =>
                                FocusManager.instance.primaryFocus?.unfocus(),
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            enabled: !_isViewingHistory,
                            textAlign: TextAlign.center,
                            decoration: _inputDecoration('Weight (kg)', Colors.black),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              textBaseline: TextBaseline.alphabetic,
                            ),
                            controller: _weightController,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            onTapOutside: (_) {
                              FocusManager.instance.primaryFocus?.unfocus();
                              _parseThreshold();
                            },
                            onSubmitted: (_) => _parseThreshold(),
                            onChanged: (_) => _parseThreshold(),
                            enabled: !_isViewingHistory,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d*')),
                            ],
                            textAlign: TextAlign.center,
                            decoration: _inputDecoration('Min Threshold (m/s)', Colors.red),
                            controller: _minThresholdController,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // ── Exercise dropdown ──────────────────────────────────────────
                  SmallCenteredPanel(
                    child: IgnorePointer(
                      ignoring: _isViewingHistory,
                      child: Opacity(
                        opacity: _isViewingHistory ? 0.5 : 1.0,
                        child: DropdownButtonFormField<String>(
                          value: _selectedExercise,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'Select Exercise',
                            labelStyle: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.black54,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(color: Colors.blue, width: 1.5),
                            ),
                            filled: true,
                            fillColor: Colors.transparent,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          ),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded),
                          items: _exercises.map((ex) {
                            return DropdownMenuItem<String>(
                              value: ex,
                              child: Text(ex,
                                  style: const TextStyle(
                                      fontSize: 13, fontWeight: FontWeight.w600)),
                            );
                          }).toList(),
                          onChanged: _onExerciseChanged,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // ── Main VBT panel ─────────────────────────────────────────────
                  SmallCenteredPanel(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Chart title
                        Text(
                          _chartTitle,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),

                        // Exercise tabs (history view only)
                        if (_isViewingHistory) ...[
                          _buildHistoryExerciseTabs(),
                          const SizedBox(height: 8),
                        ],

                        // ── Graph / Target switcher content ───────────────────
                        if (_viewMode == _VbtViewMode.graph) ...[
                          _buildSfBarChart(),
                          const SizedBox(height: 10),
                          _buildLegend(),
                        ] else ...[
                          _buildTargetVelocityCard(),
                          const SizedBox(height: 10),
                          _buildLegend(),
                        ],

                        // Controls (hidden while viewing history)
                        if (!_isViewingHistory) ...[
                          const SizedBox(height: 12),
                          _buildStatsRow(),
                          const SizedBox(height: 12),
                          _buildRepControls(),
                          const SizedBox(height: 8),
                          _buildSetControls(),
                        ],

                        // In-session exercise table
                        if (!_isViewingHistory) _buildSessionExerciseTable(),

                        // Group Mode toggle (coach/team only)
                        if (_isCoachOrTeam && !_isViewingHistory) ...[
                          const SizedBox(height: 12),
                          _buildGroupModeToggle(),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ── Trend chart ────────────────────────────────────────────────
                  if (_displayMeans.isNotEmpty) ...[
                    SmallCenteredPanel(child: _buildMeanTrendChart()),
                    const SizedBox(height: 12),
                  ],

                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),

          // ── Floating nav bar ───────────────────────────────────────────────────
          Positioned(
            left: 24,
            bottom: 10,
            right: 24,
            child: Container(
              decoration: BoxDecoration(
                color: const Color.fromARGB(0, 255, 255, 255).withOpacity(0),
              ),
              child: CustomNavBar(selectedIndex: 4),
            ),
          ),
        ],
      ),
    );

    // On web, centre the mobile-width layout and cap it at 480 px
    if (kIsWeb) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: content,
        ),
      );
    }
    return content;
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // ── NEW: Live Session Header  ──────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildLiveSessionHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Live indicator
          GestureDetector(
            onTap: () {
              // Toggle for demo — replace with real device connection logic
              setState(() => _isDeviceConnected = !_isDeviceConnected);
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: _isDeviceConnected ? const Color(0xFF22C55E) : Colors.red,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (_isDeviceConnected
                                ? const Color(0xFF22C55E)
                                : Colors.red)
                            .withOpacity(0.45),
                        blurRadius: 6,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Live Session',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _isDeviceConnected ? Colors.black87 : Colors.black54,
                      ),
                    ),
                    Text(
                      _isDeviceConnected ? 'Device connected' : 'No device',
                      style: TextStyle(
                        fontSize: 10,
                        color: _isDeviceConnected
                            ? const Color(0xFF22C55E)
                            : Colors.red.shade400,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Right: Graph / Target toggle + History button
          Row(
            children: [
              // History icon
              IconButton(
                tooltip: 'Session History',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Builder(builder: (context) {
                  final historyCount = ref.watch(vbtHistoryProvider).length;
                  return Badge(
                    isLabelVisible: historyCount > 0,
                    label: Text(
                      historyCount.toString(),
                      style: const TextStyle(fontSize: 9),
                    ),
                    child: const Icon(Icons.history_rounded, size: 22, color: Colors.blue),
                  );
                }),
                onPressed: _showHistorySheet,
              ),
              const SizedBox(width: 8),

              // Graph / Target segmented control
              Container(
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _viewToggleBtn('Graph', _VbtViewMode.graph),
                    _viewToggleBtn('Target', _VbtViewMode.target),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _viewToggleBtn(String label, _VbtViewMode mode) {
    final selected = _viewMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _viewMode = mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  )
                ]
              : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected ? Colors.black87 : Colors.black45,
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // ── NEW: Athlete selector (coach/team) ─────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildAthleteSelector() {
    final rosterState     = ref.watch(athleteRosterProvider);
    final isLoading       = rosterState.isLoading;
    final athletes        = rosterState.athletes;

    return SmallCenteredPanel(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        // Disable tap while loading athletes, viewing history, or no roster yet
        onTap: (_isViewingHistory || isLoading || athletes.isEmpty)
            ? null
            : _showAthletePicker,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: [
              // Avatar — show spinner while fetching
              isLoading
                  ? const SizedBox(
                      width: 40,
                      height: 40,
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  : CircleAvatar(
                      radius: 20,
                      backgroundColor: Colors.blue.shade600,
                      child: Text(
                        _selectedAthlete?.initials ?? '?',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
              const SizedBox(width: 12),

              // Name + subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isLoading
                          ? 'Loading athletes…'
                          : (_selectedAthlete?.name ?? 'No athletes found'),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: (isLoading || _selectedAthlete == null)
                            ? Colors.black45
                            : Colors.black87,
                      ),
                    ),
                    Text(
                      isLoading ? 'Please wait' : 'Tap to switch athlete',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                    ),
                  ],
                ),
              ),

              // Icon only when not loading
              if (!isLoading) ...[
                Icon(Icons.group_rounded, size: 20, color: Colors.blue.shade400),
                const SizedBox(width: 4),
                Icon(Icons.keyboard_arrow_down_rounded,
                    size: 20, color: Colors.grey.shade400),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showAthletePicker() {
    final athletes = ref.read(athleteRosterProvider).athletes;
    if (athletes.isEmpty) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle bar
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Header row — title + optional refresh button
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    const Text(
                      'Select Athlete',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const Spacer(),
                    // Re-fetch roster in case new athletes were added
                    IconButton(
                      tooltip: 'Refresh roster',
                      icon: const Icon(Icons.refresh_rounded,
                          size: 20, color: Colors.blue),
                      onPressed: () {
                        Navigator.pop(ctx);
                        ref.invalidate(athleteRosterProvider);
                      },
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Athlete list — sorted alphabetically
              ...(List<Athlete>.from(athletes)
                    ..sort((a, b) => a.name.compareTo(b.name)))
                  .map((athlete) {
                final isSelected = athlete.id == _selectedAthlete?.id;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        isSelected ? Colors.blue : Colors.blue.shade50,
                    child: Text(
                      athlete.initials,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.blue,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  title: Text(
                    athlete.name,
                    style: TextStyle(
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(Icons.check_rounded, color: Colors.blue)
                      : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    _onAthleteChanged(athlete);
                  },
                );
              }),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // ── NEW: Target velocity card ──────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildTargetVelocityCard() {
    final velocity  = _currentRepData.isNotEmpty ? _lastRepVelocity : _liveMean;
    final threshold = _displayThreshold;
    final diff      = velocity - threshold;
    final isAbove   = velocity > threshold;
    final isAtThreshold = diff.abs() < 0.01;

    // Color scheme
    final Color cardColor = isAtThreshold
        ? const Color(0xFFFFC107)
        : isAbove
            ? const Color(0xFF16A34A)
            : const Color(0xFFDC2626);

    final Color statusBg = isAtThreshold
        ? const Color(0xFFFFFBEB)
        : isAbove
            ? const Color(0xFFF0FDF4)
            : const Color(0xFFFEF2F2);

    final Color statusText = isAtThreshold
        ? const Color(0xFFD97706)
        : isAbove
            ? const Color(0xFF16A34A)
            : const Color(0xFFDC2626);

    final String statusLabel = isAtThreshold
        ? '≈ At Threshold'
        : isAbove
            ? '✓ Above Threshold'
            : '✗ Below Threshold';

    return Column(
      children: [
        // Big velocity display
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: cardColor.withOpacity(0.35),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                velocity > 0 ? velocity.toStringAsFixed(2) : '—',
                style: const TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'm/s',
                style: TextStyle(
                  fontSize: 18,
                  color: Colors.white70,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Status badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: statusBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: statusText.withOpacity(0.3)),
          ),
          child: Text(
            statusLabel,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: statusText,
            ),
          ),
        ),

        const SizedBox(height: 10),

        // Threshold + Diff row
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Threshold: ',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            Text(
              '${threshold.toStringAsFixed(2)} m/s',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            if (velocity > 0) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text('·', style: TextStyle(color: Colors.grey.shade400)),
              ),
              Text(
                'Diff: ',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              Text(
                '${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(2)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isAbove ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // ── Group Mode toggle ──────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildGroupModeToggle() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.group_rounded, size: 20, color: Colors.grey.shade500),
          const SizedBox(width: 10),
          const Text(
            'Group Mode',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const Spacer(),
          Switch.adaptive(
            value: _groupMode,
            activeColor: Colors.blue,
            onChanged: (v) => setState(() => _groupMode = v),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // History banner
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildHistoryBanner() {
    final exerciseName = _viewingEntry != null && _viewingEntry!.exercises.isNotEmpty
        ? _viewingEntry!.exercises[_viewingExerciseIndex].exercise
        : '';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Row(
        children: [
          const Icon(Icons.visibility_rounded, size: 16, color: Colors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatDate(_viewingEntry!.date),
                  style: const TextStyle(fontSize: 11, color: Colors.blueGrey),
                ),
                Text(
                  exerciseName,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.blue,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _exitHistoryView,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(60, 28),
            ),
            child: const Text('Exit view',
                style: TextStyle(fontSize: 11, color: Colors.blue)),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Bar chart
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildSfBarChart() {
    final data      = _displayReps;
    final threshold = _displayThreshold;

    final allV    = data.map((d) => d.velocity).toList();
    final double yMin = allV.isEmpty
        ? 0.0
        : (allV.reduce(min) - 0.15).clamp(0.0, double.infinity);
    final double yMax = allV.isEmpty ? 1.6 : allV.reduce(max) + 0.20;

    return SizedBox(
      height: 220,
      child: SfCartesianChart(
        margin: EdgeInsets.zero,
        plotAreaBorderWidth: 0,
        backgroundColor: Colors.transparent,
        primaryXAxis: CategoryAxis(
          labelStyle: const TextStyle(fontSize: 8, color: Colors.black54),
          majorGridLines: const MajorGridLines(width: 0),
          axisLine: const AxisLine(width: 0.5, color: Colors.black26),
          labelRotation: -30,
          plotBands: _buildSetDividers(data),
        ),
        primaryYAxis: NumericAxis(
          minimum: yMin,
          maximum: yMax,
          interval: 0.3,
          labelStyle: const TextStyle(fontSize: 9, color: Colors.black54),
          axisLine: const AxisLine(width: 0),
          majorGridLines: const MajorGridLines(
            width: 0.5,
            color: Colors.black12,
            dashArray: <double>[4, 4],
          ),
          plotBands: [
            PlotBand(
              isVisible: true,
              start: threshold,
              end: threshold,
              borderColor: Colors.red,
              borderWidth: 1.5,
              dashArray: const <double>[6, 4],
            ),
          ],
        ),
        tooltipBehavior: TooltipBehavior(
          enable: true,
          format: 'point.x : point.y m/s',
          tooltipPosition: TooltipPosition.pointer,
        ),
        series: <CartesianSeries>[
          ColumnSeries<RepVelocityData, String>(
            dataSource: data,
            xValueMapper: (d, _) => d.label,
            yValueMapper: (d, _) => d.velocity,
            pointColorMapper: (d, _) {
              final isLive = _currentRepData.contains(d);
              if (d.velocity > threshold) {
                return isLive ? const Color(0xFF2E7D32) : const Color(0xFF4CAF50);
              }
              if (d.velocity < threshold) {
                return isLive ? const Color(0xFFB71C1C) : const Color(0xFFE53935);
              }
              return const Color(0xFFFFC107);
            },
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4),
              topRight: Radius.circular(4),
            ),
            dataLabelSettings: const DataLabelSettings(
              isVisible: true,
              labelAlignment: ChartDataLabelAlignment.top,
              textStyle: TextStyle(
                fontSize: 8,
                color: Colors.black54,
                fontWeight: FontWeight.bold,
              ),
            ),
            dataLabelMapper: (d, _) => d.velocity.toStringAsFixed(2),
            width: 0.6,
            spacing: 0.1,
            animationDuration: 300,
          ),
        ],
      ),
    );
  }

  List<PlotBand> _buildSetDividers(List<RepVelocityData> data) {
    if (data.isEmpty) return [];
    final dividers  = <PlotBand>[];
    final int maxSet = data.map((d) => d.setIndex).reduce(max);
    for (int s = 1; s < maxSet; s++) {
      final lastIndex = data.lastIndexWhere((d) => d.setIndex == s);
      if (lastIndex != -1 && lastIndex < data.length - 1) {
        dividers.add(
          PlotBand(
            isVisible: true,
            start: data[lastIndex].label,
            end: data[lastIndex].label,
            borderColor: Colors.black26,
            borderWidth: 1,
            dashArray: const <double>[4, 4],
          ),
        );
      }
    }
    return dividers;
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Legend
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildLegend() {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 4,
      children: [
        _legendItem(const Color(0xFF4CAF50), 'Above'),
        _legendItem(const Color(0xFFFFC107), 'Warning'),
        _legendItem(const Color(0xFFE53935), 'Below'),
        _legendItemDashed(Colors.red, 'Threshold'),
      ],
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.black54)),
      ],
    );
  }

  Widget _legendItemDashed(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 20,
          height: 12,
          child: CustomPaint(painter: _DottedLinePainter(color: color)),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.black54)),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Stats row
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildStatsRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _statBadge('Sets', _setCounter.toString(), Colors.blue),
        _statBadge('Reps', _repCounter.toString(), Colors.orange),
        _statBadge(
          'Live Mean',
          _currentRepData.isEmpty ? '-' : _liveMean.toStringAsFixed(2),
          Colors.purple,
        ),
        _statBadge(
          'Threshold',
          '${_minThreshold.toStringAsFixed(2)} m/s',
          Colors.red,
        ),
      ],
    );
  }

  Widget _statBadge(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
        ),
        Text(label, style: const TextStyle(fontSize: 9, color: Colors.black54)),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Controls
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildRepControls() {
    return Row(
      children: [
        Expanded(
          child: _ctrlBtn(
            '− Rep',
            Colors.grey.shade300,
            Colors.black87,
            _repCounter > 0 ? _removeRep : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ctrlBtn(
            _repCounter >= _maxReps ? '+ Rep (max)' : '+ Rep',
            Colors.blue,
            Colors.white,
            _repCounter < _maxReps ? _addRep : null,
          ),
        ),
      ],
    );
  }

  Widget _buildSetControls() {
    return Row(
      children: [
        Expanded(
          child: _ctrlBtn(
            '− Set',
            Colors.grey.shade300,
            Colors.black87,
            _setCounter > 0 ? _removeSet : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ctrlBtn(
            'Next Set →',
            Colors.blue,
            Colors.white,
            _currentRepData.isNotEmpty && _setCounter < _maxSets ? _nextSet : null,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ctrlBtn('End Session', Colors.red.shade400, Colors.white, _endSession),
        ),
      ],
    );
  }

  Widget _ctrlBtn(String label, Color bg, Color fg, VoidCallback? onPressed) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: Colors.grey.shade200,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(vertical: 12),
        elevation: 2,
      ),
      onPressed: onPressed,
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        textAlign: TextAlign.center,
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Trend chart
  // ─────────────────────────────────────────────────────────────────────────────

  Widget _buildMeanTrendChart() {
    final means     = _displayMeans;
    final threshold = _displayThreshold;

    final chartData = means
        .asMap()
        .entries
        .map((e) => _SetMeanData(e.key + 1, e.value))
        .toList();

    final double yMin = (means.reduce(min) - 0.15).clamp(0.0, double.infinity);
    final double yMax = means.reduce(max) + 0.20;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Set Mean Velocity Trend',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 200,
          child: SfCartesianChart(
            margin: EdgeInsets.zero,
            plotAreaBorderWidth: 0,
            primaryXAxis: NumericAxis(
              title: AxisTitle(
                  text: 'Set', textStyle: const TextStyle(fontSize: 10)),
              interval: 1,
              majorGridLines: const MajorGridLines(width: 0),
            ),
            primaryYAxis: NumericAxis(
              title: AxisTitle(
                  text: 'Mean (m/s)', textStyle: const TextStyle(fontSize: 10)),
              minimum: yMin,
              maximum: yMax,
              plotBands: [
                PlotBand(
                  isVisible: true,
                  start: threshold,
                  end: threshold,
                  borderColor: Colors.red,
                  borderWidth: 2,
                  dashArray: const <double>[6, 4],
                  text: 'Threshold ${threshold.toStringAsFixed(2)} m/s',
                  textStyle: const TextStyle(fontSize: 9, color: Colors.red),
                  verticalTextAlignment: TextAnchor.end,
                ),
              ],
            ),
            tooltipBehavior: TooltipBehavior(enable: true, header: 'Set'),
            series: <CartesianSeries>[
              AreaSeries<_SetMeanData, int>(
                dataSource: chartData,
                xValueMapper: (d, _) => d.set,
                yValueMapper: (d, _) => d.mean,
                color: Colors.blue.withOpacity(0.15),
                borderWidth: 0,
              ),
              LineSeries<_SetMeanData, int>(
                dataSource: chartData,
                xValueMapper: (d, _) => d.set,
                yValueMapper: (d, _) => d.mean,
                color: Colors.blue,
                width: 2.5,
                markerSettings: const MarkerSettings(
                  isVisible: true,
                  shape: DataMarkerType.circle,
                  width: 8,
                  height: 8,
                  color: Colors.white,
                  borderColor: Colors.blue,
                  borderWidth: 2,
                ),
                dataLabelSettings: const DataLabelSettings(
                  isVisible: true,
                  labelAlignment: ChartDataLabelAlignment.top,
                  textStyle: TextStyle(fontSize: 9, color: Colors.black54),
                ),
                dataLabelMapper: (d, _) => d.mean.toStringAsFixed(2),
              ),
            ],
          ),
        ),
      ],
    );
  }
}