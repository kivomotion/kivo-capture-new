// Shared velocity graph widget for use in summary and detailed insight views
import 'package:flutter/material.dart';
import 'package:kivomotion/global_data.dart';

class VelocityGraphWidget extends StatefulWidget {
  final String athleteId;
  final List<Map<String, dynamic>> data;
  final List<Map<String, dynamic>> periods;
  final List<Map<String, dynamic>>? segments;
  final bool isEditMode;
  final double globalMinSeconds;
  final double globalMaxSeconds;
  final Function(double start, double end)? onPeriodCreated;
  final Function(Map<String, dynamic> period)? onPeriodTapped;
  final Map<String, dynamic>? selectedPeriod;
  final Function(Map<String, dynamic> updatedPeriod)? onPeriodUpdated;
  final String? teamCutPeriodId;

  const VelocityGraphWidget({
    Key? key,
    required this.athleteId,
    required this.data,
    required this.periods,
    this.segments,
    required this.isEditMode,
    required this.globalMinSeconds,
    required this.globalMaxSeconds,
    this.onPeriodCreated,
    this.onPeriodTapped,
    this.selectedPeriod,
    this.onPeriodUpdated,
    this.teamCutPeriodId,
  }) : super(key: key);

  @override
  State<VelocityGraphWidget> createState() => _VelocityGraphWidgetState();
}

class _VelocityGraphWidgetState extends State<VelocityGraphWidget> {
  double? _dragStart;
  double? _dragEnd;
  double? _hoverPosition;
  String? _draggingMarker;

  @override
  void didUpdateWidget(VelocityGraphWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedPeriod != null && _draggingMarker == null) {
      final athleteIds = widget.selectedPeriod!['athleteIds'] as List?;
      if (athleteIds != null && athleteIds.contains(widget.athleteId)) {
        final athletes = widget.selectedPeriod!['athletes'] as Map<String, dynamic>?;
        final athleteData = athletes?[widget.athleteId] as Map<String, dynamic>?;
        if (athleteData != null) {
          final startSeconds = (athleteData['startSeconds'] as num?)?.toDouble();
          final endSeconds = (athleteData['endSeconds'] as num?)?.toDouble();
          if (startSeconds != null && endSeconds != null && _dragStart == null && _dragEnd == null) {
            setState(() {
              _dragStart = startSeconds;
              _dragEnd = endSeconds;
            });
          }
        }
      }
    } else if (widget.selectedPeriod == null && _draggingMarker == null) {
      if (_dragStart != null || _dragEnd != null) {
        setState(() {
          _dragStart = null;
          _dragEnd = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        return MouseRegion(
          onHover: (event) {
            if (!widget.isEditMode) {
              setState(() {
                _hoverPosition = event.localPosition.dx;
              });
            }
          },
          onExit: (_) {
            setState(() {
              _hoverPosition = null;
            });
          },
          child: GestureDetector(
            onPanStart: widget.isEditMode
                ? (details) {
                    final dragSeconds = _positionToSeconds(details.localPosition.dx, width);
                    for (final period in widget.periods) {
                      final athleteIds = period['athleteIds'] as List?;
                      if (athleteIds != null && athleteIds.contains(widget.athleteId)) {
                        final athletes = period['athletes'] as Map<String, dynamic>?;
                        final athleteData = athletes?[widget.athleteId] as Map<String, dynamic>?;
                        if (athleteData != null) {
                          final startSeconds = (athleteData['startSeconds'] as num?)?.toDouble();
                          final endSeconds = (athleteData['endSeconds'] as num?)?.toDouble();
                          if (startSeconds != null && endSeconds != null) {
                            final range = widget.globalMaxSeconds - widget.globalMinSeconds;
                            final tolerance = range * 0.01;
                            if ((dragSeconds - startSeconds).abs() < tolerance) {
                              if (widget.onPeriodTapped != null) {
                                widget.onPeriodTapped!(period);
                              }
                              setState(() {
                                _draggingMarker = 'start';
                                _dragStart = startSeconds;
                                _dragEnd = endSeconds;
                              });
                              return;
                            }
                            if ((dragSeconds - endSeconds).abs() < tolerance) {
                              if (widget.onPeriodTapped != null) {
                                widget.onPeriodTapped!(period);
                              }
                              setState(() {
                                _draggingMarker = 'end';
                                _dragStart = startSeconds;
                                _dragEnd = endSeconds;
                              });
                              return;
                            }
                          }
                        }
                      }
                    }
                    setState(() {
                      _dragStart = dragSeconds;
                      _dragEnd = dragSeconds;
                      _draggingMarker = 'creating';
                    });
                  }
                : null,
            onPanUpdate: widget.isEditMode
                ? (details) {
                    final dragSeconds = _positionToSeconds(details.localPosition.dx, width);
                    if (_draggingMarker != null) {
                      setState(() {
                        if (_draggingMarker == 'start') {
                          _dragStart = dragSeconds.clamp(widget.globalMinSeconds, _dragEnd ?? widget.globalMaxSeconds);
                        } else if (_draggingMarker == 'end') {
                          _dragEnd = dragSeconds.clamp(_dragStart ?? widget.globalMinSeconds, widget.globalMaxSeconds);
                        } else if (_draggingMarker == 'creating') {
                          _dragEnd = dragSeconds.clamp(widget.globalMinSeconds, widget.globalMaxSeconds);
                        }
                      });
                    }
                  }
                : null,
            onPanEnd: widget.isEditMode
                ? (_) {
                    if (_draggingMarker == 'creating' && _dragStart != null && _dragEnd != null) {
                      final finalStart = _dragStart!;
                      final finalEnd = _dragEnd!;
                      final start = finalStart < finalEnd ? finalStart : finalEnd;
                      final end = finalStart < finalEnd ? finalEnd : finalStart;
                      if ((end - start).abs() >= 1.0) {
                        if (widget.onPeriodCreated != null) {
                          widget.onPeriodCreated!(start, end);
                        }
                      }
                      setState(() {
                        _dragStart = null;
                        _dragEnd = null;
                        _draggingMarker = null;
                      });
                    } else if (_draggingMarker != null && _dragStart != null && _dragEnd != null && widget.selectedPeriod != null) {
                      final finalStart = _dragStart!;
                      final finalEnd = _dragEnd!;
                      final updatedPeriod = Map<String, dynamic>.from(widget.selectedPeriod!);
                      final athletes = Map<String, dynamic>.from(updatedPeriod['athletes'] as Map<String, dynamic>);
                      final periodId = updatedPeriod['id'] as String?;
                      final isTeamCut = widget.teamCutPeriodId != null && widget.teamCutPeriodId == periodId;
                      if (isTeamCut) {
                        for (final aid in athletes.keys) {
                          final athleteData = Map<String, dynamic>.from(athletes[aid] as Map<String, dynamic>);
                          athleteData['startSeconds'] = finalStart;
                          athleteData['endSeconds'] = finalEnd;
                          athleteData['duration'] = finalEnd - finalStart;
                          athletes[aid] = athleteData;
                        }
                      } else {
                        if (athletes.containsKey(widget.athleteId)) {
                          final athleteData = Map<String, dynamic>.from(athletes[widget.athleteId] as Map<String, dynamic>);
                          athleteData['startSeconds'] = finalStart;
                          athleteData['endSeconds'] = finalEnd;
                          athleteData['duration'] = finalEnd - finalStart;
                          athletes[widget.athleteId] = athleteData;
                        }
                      }
                      updatedPeriod['athletes'] = athletes;
                      if (widget.onPeriodUpdated != null) {
                        widget.onPeriodUpdated!(updatedPeriod);
                      }
                      setState(() {
                        _draggingMarker = null;
                      });
                    } else {
                      setState(() {
                        _draggingMarker = null;
                        _dragStart = null;
                        _dragEnd = null;
                      });
                    }
                  }
                : null,
            child: CustomPaint(
              size: Size(width, height),
              painter: VelocityGraphPainter(
                data: widget.data,
                periods: widget.periods,
                segments: widget.segments,
                athleteId: widget.athleteId,
                globalMinSeconds: widget.globalMinSeconds,
                globalMaxSeconds: widget.globalMaxSeconds,
                dragStart: _dragStart,
                dragEnd: _dragEnd,
                hoverPosition: _hoverPosition,
                isEditMode: widget.isEditMode,
                selectedPeriod: widget.selectedPeriod,
                draggingMarker: _draggingMarker,
              ),
            ),
          ),
        );
      },
    );
  }

  double _positionToSeconds(double dx, double width) {
    final range = widget.globalMaxSeconds - widget.globalMinSeconds;
    return widget.globalMinSeconds + (dx / width) * range;
  }
}

class VelocityGraphPainter extends CustomPainter {
  final List<Map<String, dynamic>> data;
  final List<Map<String, dynamic>> periods;
  final List<Map<String, dynamic>>? segments;
  final String athleteId;
  final double globalMinSeconds;
  final double globalMaxSeconds;
  final double? dragStart;
  final double? dragEnd;
  final double? hoverPosition;
  final bool isEditMode;
  final Map<String, dynamic>? selectedPeriod;
  final String? draggingMarker;

  VelocityGraphPainter({
    required this.data,
    required this.periods,
    this.segments,
    required this.athleteId,
    required this.globalMinSeconds,
    required this.globalMaxSeconds,
    this.dragStart,
    this.dragEnd,
    this.hoverPosition,
    required this.isEditMode,
    this.selectedPeriod,
    this.draggingMarker,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    final range = globalMaxSeconds - globalMinSeconds;
    if (range <= 0) return;
    if (!isEditMode && segments != null && segments!.isNotEmpty) {
      const defaultBlueColor = Color(0xFF4A90D9);
      for (int i = 0; i < segments!.length; i++) {
        final seg = segments![i];
        final startSeconds = (seg['startSeconds'] as num?)?.toDouble();
        final endSeconds = (seg['endSeconds'] as num?)?.toDouble();
        if (startSeconds != null && endSeconds != null) {
          final startX = ((startSeconds - globalMinSeconds) / range) * size.width;
          final endX = ((endSeconds - globalMinSeconds) / range) * size.width;
          final color = defaultBlueColor.withOpacity(0.3);
          final segmentPaint = Paint()
            ..color = color
            ..style = PaintingStyle.fill;
          canvas.drawRect(
            Rect.fromLTRB(startX.clamp(0.0, size.width), 0, endX.clamp(0.0, size.width), size.height),
            segmentPaint,
          );
        }
      }
    }
    if (isEditMode) {
      const defaultBlueColor = Color(0xFF4A90D9);
      for (final period in periods) {
        final athleteIds = period['athleteIds'] as List?;
        if (athleteIds != null && athleteIds.contains(athleteId)) {
          final athletes = period['athletes'] as Map<String, dynamic>?;
          final athleteData = athletes?[athleteId] as Map<String, dynamic>?;
          if (athleteData != null) {
            final startSeconds = (athleteData['startSeconds'] as num?)?.toDouble();
            final endSeconds = (athleteData['endSeconds'] as num?)?.toDouble();
            if (startSeconds != null && endSeconds != null) {
              final startX = ((startSeconds - globalMinSeconds) / range) * size.width;
              final endX = ((endSeconds - globalMinSeconds) / range) * size.width;
              final color = defaultBlueColor.withOpacity(0.3);
              final periodPaint = Paint()
                ..color = color
                ..style = PaintingStyle.fill;
              canvas.drawRect(
                Rect.fromLTRB(startX.clamp(0.0, size.width), 0, endX.clamp(0.0, size.width), size.height),
                periodPaint,
              );
              final borderPaint = Paint()
                ..color = defaultBlueColor.withOpacity(0.6)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1;
              if (startX >= 0 && startX <= size.width) {
                canvas.drawLine(Offset(startX, 0), Offset(startX, size.height), borderPaint);
              }
              if (endX >= 0 && endX <= size.width) {
                canvas.drawLine(Offset(endX, 0), Offset(endX, size.height), borderPaint);
              }
            }
          }
        }
      }
    }
    if (isEditMode && selectedPeriod != null) {
      final athleteIds = selectedPeriod!['athleteIds'] as List?;
      if (athleteIds != null && athleteIds.contains(athleteId)) {
        final athletes = selectedPeriod!['athletes'] as Map<String, dynamic>?;
        final athleteData = athletes?[athleteId] as Map<String, dynamic>?;
        if (athleteData != null) {
          var startSeconds = dragStart ?? (athleteData['startSeconds'] as num?)?.toDouble();
          var endSeconds = dragEnd ?? (athleteData['endSeconds'] as num?)?.toDouble();
          if (startSeconds != null && endSeconds != null) {
            final startX = ((startSeconds - globalMinSeconds) / range) * size.width;
            final endX = ((endSeconds - globalMinSeconds) / range) * size.width;
            if (draggingMarker != null) {
              final markerColor = const Color.fromARGB(255, 255, 102, 0);
              final linePaint = Paint()
                ..color = markerColor
                ..strokeWidth = 2
                ..style = PaintingStyle.stroke;
              canvas.drawLine(Offset(startX, 0), Offset(startX, size.height), linePaint);
              canvas.drawLine(Offset(endX, 0), Offset(endX, size.height), linePaint);
              if (startX >= 0 && startX <= size.width) {
                _drawBracketMarker(
                  canvas, 
                  startX, 
                  size.height, 
                  'start', 
                  markerColor,
                  isDragging: draggingMarker == 'start',
                );
              }
              if (endX >= 0 && endX <= size.width) {
                _drawBracketMarker(
                  canvas,
                  endX,
                  size.height,
                  'end',
                  markerColor,
                  isDragging: draggingMarker == 'end',
                );
              }
            }
          }
        }
      }
    }
    if (dragStart != null && dragEnd != null && draggingMarker != null) {
      final startX = ((dragStart! - globalMinSeconds) / range) * size.width;
      final endX = ((dragEnd! - globalMinSeconds) / range) * size.width;
      final selectionPaint = Paint()
        ..color = const Color(0xFFFFA500).withOpacity(0.3)
        ..style = PaintingStyle.fill;
      canvas.drawRect(
        Rect.fromLTRB(
          startX.clamp(0.0, size.width),
          0,
          endX.clamp(0.0, size.width),
          size.height,
        ),
        selectionPaint,
      );
    }
    double maxVelocity = 0;
    for (final point in data) {
      final vel = (point['velocity'] as num).toDouble();
      if (vel > maxVelocity) maxVelocity = vel;
    }
    maxVelocity = maxVelocity.clamp(10.0, 35.0);
    final path = Path();
    final highSpeedPath = Path();
    bool pathStarted = false;
    bool highSpeedStarted = false;
    final highSpeedThreshold = 18.0;
    for (int i = 0; i < data.length; i++) {
      final point = data[i];
      final seconds = (point['seconds'] as num).toDouble();
      final velocity = (point['velocity'] as num).toDouble();
      final x = ((seconds - globalMinSeconds) / range) * size.width;
      final y = size.height - (velocity / maxVelocity) * size.height * 0.9;
      if (x < 0 || x > size.width) continue;
      if (!pathStarted) {
        path.moveTo(x, size.height);
        path.lineTo(x, y);
        pathStarted = true;
      } else {
        path.lineTo(x, y);
      }
      if (velocity >= highSpeedThreshold) {
        if (!highSpeedStarted) {
          highSpeedPath.moveTo(x, size.height);
          highSpeedPath.lineTo(x, y);
          highSpeedStarted = true;
        } else {
          highSpeedPath.lineTo(x, y);
        }
      } else if (highSpeedStarted) {
        highSpeedPath.lineTo(x, size.height);
        highSpeedStarted = false;
      }
    }
    if (data.isNotEmpty && pathStarted) {
      final lastSeconds = (data.last['seconds'] as num).toDouble();
      final lastX = ((lastSeconds - globalMinSeconds) / range) * size.width;
      path.lineTo(lastX.clamp(0.0, size.width), size.height);
      path.close();
    }
    if (highSpeedStarted) {
      final lastSeconds = (data.last['seconds'] as num).toDouble();
      final lastX = ((lastSeconds - globalMinSeconds) / range) * size.width;
      highSpeedPath.lineTo(lastX.clamp(0.0, size.width), size.height);
    }
    final basePaint = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, basePaint);
    final highSpeedPaint = Paint()
      ..color = Colors.grey.shade800
      ..style = PaintingStyle.fill;
    canvas.drawPath(highSpeedPath, highSpeedPaint);
    if (hoverPosition != null && !isEditMode) {
      final linePaint = Paint()
        ..color = Colors.white.withOpacity(0.6)
        ..strokeWidth = 1;
      canvas.drawLine(
        Offset(hoverPosition!, 0),
        Offset(hoverPosition!, size.height),
        linePaint,
      );
    }
  }

  void _drawBracketMarker(
    Canvas canvas,
    double x,
    double height,
    String type,
    Color color, {
    bool isDragging = false,
  }) {
    if (x < 0 || x > 5000) return;
    final trianglePaint = Paint()
      ..color = isDragging ? color : color.withOpacity(0.9)
      ..style = PaintingStyle.fill;
    final topTrianglePath = Path();
    if (type == 'start') {
      topTrianglePath.moveTo(x, 0);
      topTrianglePath.lineTo(x + 10, 0);
      topTrianglePath.lineTo(x, 14);
      topTrianglePath.close();
    } else {
      topTrianglePath.moveTo(x, 0);
      topTrianglePath.lineTo(x - 10, 0);
      topTrianglePath.lineTo(x, 14);
      topTrianglePath.close();
    }
    canvas.drawPath(topTrianglePath, trianglePaint);
    final bottomTrianglePath = Path();
    if (type == 'start') {
      bottomTrianglePath.moveTo(x, height);
      bottomTrianglePath.lineTo(x + 10, height);
      bottomTrianglePath.lineTo(x, height - 14);
      bottomTrianglePath.close();
    } else {
      bottomTrianglePath.moveTo(x, height);
      bottomTrianglePath.lineTo(x - 10, height);
      bottomTrianglePath.lineTo(x, height - 14);
      bottomTrianglePath.close();
    }
    canvas.drawPath(bottomTrianglePath, trianglePaint);
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = isDragging ? 2 : 1;
    canvas.drawPath(topTrianglePath, borderPaint);
    canvas.drawPath(bottomTrianglePath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant VelocityGraphPainter oldDelegate) {
    return oldDelegate.data != data ||
        oldDelegate.periods != periods ||
        oldDelegate.dragStart != dragStart ||
        oldDelegate.dragEnd != dragEnd ||
        oldDelegate.hoverPosition != hoverPosition ||
        oldDelegate.isEditMode != isEditMode ||
        oldDelegate.selectedPeriod != selectedPeriod ||
        oldDelegate.draggingMarker != draggingMarker;
  }
}
