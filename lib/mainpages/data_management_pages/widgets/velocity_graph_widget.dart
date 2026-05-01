import 'package:flutter/material.dart';
import 'package:kivomotion/global_data.dart';

class VelocityGraphWidget extends StatefulWidget {
  final String athleteId;
  final String? athleteName;
  final List<Map<String, dynamic>> data; // rows with 'seconds' and 'velocity'
  final List<Map<String, dynamic>> periods;
  final List<Map<String, dynamic>>? segments; // Auto-detected segments for view mode
  final bool isEditMode;
  final double globalMinSeconds;
  final double globalMaxSeconds;
  final Function(double start, double end)? onPeriodCreated;
  final Function(Map<String, dynamic> period)? onPeriodTapped;
  final Map<String, dynamic>? selectedPeriod; // Currently selected period for drag-editing
  final Function(Map<String, dynamic> updatedPeriod)? onPeriodUpdated;
  final String? teamCutPeriodId; // Period ID that is in team cut mode

  const VelocityGraphWidget({
    Key? key,
    required this.athleteId,
    this.athleteName,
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
  String? _draggingMarker; // 'start' or 'end' when dragging a period marker

  @override
  void didUpdateWidget(VelocityGraphWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    
    // Sync local drag state with the selected period's current boundaries
    // This ensures markers always render at the correct position after updates
    if (widget.selectedPeriod != null && _draggingMarker == null) {
      final athleteIds = widget.selectedPeriod!['athleteIds'] as List?;
      if (athleteIds != null && athleteIds.contains(widget.athleteId)) {
        final athletes = widget.selectedPeriod!['athletes'] as Map<String, dynamic>?;
        final athleteData = athletes?[widget.athleteId] as Map<String, dynamic>?;
        
        if (athleteData != null) {
          final startSeconds = (athleteData['startSeconds'] as num?)?.toDouble();
          final endSeconds = (athleteData['endSeconds'] as num?)?.toDouble();
          
          // Only sync if we don't have drag values yet (initial selection)
          // Once we have drag values, trust them and don't overwrite
          if (startSeconds != null && endSeconds != null && _dragStart == null && _dragEnd == null) {
            print('DEBUG: Initial sync markers: ($startSeconds, $endSeconds)');
            setState(() {
              _dragStart = startSeconds;
              _dragEnd = endSeconds;
            });
          }
        }
      }
    } else if (widget.selectedPeriod == null && _draggingMarker == null) {
      // Clear local cache when no period is selected
      if (_dragStart != null || _dragEnd != null) {
        print('DEBUG: Clearing markers - no period selected');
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
                    
                    // Check all periods for nearby markers (not just selected period)
                    for (final period in widget.periods) {
                      final athleteIds = period['athleteIds'] as List?;
                      if (athleteIds != null && athleteIds.contains(widget.athleteId)) {
                        final athletes = period['athletes'] as Map<String, dynamic>?;
                        final athleteData = athletes?[widget.athleteId] as Map<String, dynamic>?;
                        
                        if (athleteData != null) {
                          final startSeconds = (athleteData['startSeconds'] as num?)?.toDouble();
                          final endSeconds = (athleteData['endSeconds'] as num?)?.toDouble();
                          
                          if (startSeconds != null && endSeconds != null) {
                            // Check if near start or end marker (within 2% of range)
                            final range = widget.globalMaxSeconds - widget.globalMinSeconds;
                            final tolerance = range * 0.01;
                            
                            if ((dragSeconds - startSeconds).abs() < tolerance) {
                              // Auto-select this period and start dragging its start marker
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
                              // Auto-select this period and start dragging its end marker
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
                    
                    // Not near any existing marker - start creating a new period
                    setState(() {
                      _dragStart = dragSeconds;
                      _dragEnd = dragSeconds;
                      _draggingMarker = 'creating'; // Special marker for new period creation
                    });
                  }
                : null,
            onPanUpdate: widget.isEditMode
                ? (details) {
                    final dragSeconds = _positionToSeconds(details.localPosition.dx, width);
                    
                    if (_draggingMarker != null) {
                      // Dragging a marker - update the drag positions
                      setState(() {
                        if (_draggingMarker == 'start') {
                          _dragStart = dragSeconds.clamp(widget.globalMinSeconds, _dragEnd ?? widget.globalMaxSeconds);
                        } else if (_draggingMarker == 'end') {
                          _dragEnd = dragSeconds.clamp(_dragStart ?? widget.globalMinSeconds, widget.globalMaxSeconds);
                        } else if (_draggingMarker == 'creating') {
                          // Creating new period - update end position
                          _dragEnd = dragSeconds.clamp(widget.globalMinSeconds, widget.globalMaxSeconds);
                        }
                      });
                    }
                  }
                : null,
            onPanEnd: widget.isEditMode
                ? (_) {
                    if (_draggingMarker == 'creating' && _dragStart != null && _dragEnd != null) {
                      // Creating a new period
                      final finalStart = _dragStart!;
                      final finalEnd = _dragEnd!;
                      
                      // Ensure start is before end
                      final start = finalStart < finalEnd ? finalStart : finalEnd;
                      final end = finalStart < finalEnd ? finalEnd : finalStart;
                      
                      // Only create if the period is at least 1 second long
                      if ((end - start).abs() >= 1.0) {
                        if (widget.onPeriodCreated != null) {
                          widget.onPeriodCreated!(start, end);
                        }
                      }
                      
                      // Clear the drag state
                      setState(() {
                        _dragStart = null;
                        _dragEnd = null;
                        _draggingMarker = null;
                      });
                    } else if (_draggingMarker != null && _dragStart != null && _dragEnd != null && widget.selectedPeriod != null) {
                      // Updating an existing period's markers
                      // Store the final drag values
                      final finalStart = _dragStart!;
                      final finalEnd = _dragEnd!;
                      
                      // Update the selected period with new times
                      final updatedPeriod = Map<String, dynamic>.from(widget.selectedPeriod!);
                      final athletes = Map<String, dynamic>.from(updatedPeriod['athletes'] as Map<String, dynamic>);
                      
                      // Check if this period is in team cut mode
                      final periodId = updatedPeriod['id'] as String?;
                      final isTeamCut = widget.teamCutPeriodId != null && widget.teamCutPeriodId == periodId;
                      
                      if (isTeamCut) {
                        // Update all athletes in the period
                        for (final aid in athletes.keys) {
                          final athleteData = Map<String, dynamic>.from(athletes[aid] as Map<String, dynamic>);
                          athleteData['startSeconds'] = finalStart;
                          athleteData['endSeconds'] = finalEnd;
                          athleteData['duration'] = finalEnd - finalStart;
                          athletes[aid] = athleteData;
                        }
                      } else {
                        // Update only this athlete
                        if (athletes.containsKey(widget.athleteId)) {
                          final athleteData = Map<String, dynamic>.from(athletes[widget.athleteId] as Map<String, dynamic>);
                          athleteData['startSeconds'] = finalStart;
                          athleteData['endSeconds'] = finalEnd;
                          athleteData['duration'] = finalEnd - finalStart;
                          athletes[widget.athleteId] = athleteData;
                        }
                      }
                      
                      updatedPeriod['athletes'] = athletes;
                      
                      // Call the update callback
                      if (widget.onPeriodUpdated != null) {
                        widget.onPeriodUpdated!(updatedPeriod);
                      }
                      
                      // Reset dragging marker but KEEP the drag values
                      // This ensures markers stay at the new position
                      setState(() {
                        _draggingMarker = null;
                        // Keep _dragStart and _dragEnd with the final values
                        print('DEBUG: onPanEnd - keeping markers at: ($finalStart, $finalEnd)');
                      });
                    } else {
                      // Just reset dragging marker if something went wrong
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
                athleteName: widget.athleteName,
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
  final String? athleteName;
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
    this.athleteName,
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

    // In view mode (Edit Mode OFF), draw segment backgrounds with blue color
    if (!isEditMode && segments != null && segments!.isNotEmpty) {
      // Use consistent blue color for all segments
      const defaultBlueColor = Color(0xFF4A90D9);
      
      for (int i = 0; i < segments!.length; i++) {
        final seg = segments![i];
        final startSeconds = (seg['startSeconds'] as num?)?.toDouble();
        final endSeconds = (seg['endSeconds'] as num?)?.toDouble();
        
        if (startSeconds != null && endSeconds != null) {
          final startX = ((startSeconds - globalMinSeconds) / range) * size.width;
          final endX = ((endSeconds - globalMinSeconds) / range) * size.width;
          
          // Use blue color with opacity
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

    // In edit mode, draw period backgrounds with blue color
    if (isEditMode) {
      // Use consistent blue color for all periods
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
              
              // Use blue color with opacity
              final color = AppColors.info.withOpacity(0.3);//defaultBlueColor.withOpacity(0.3);
              
              final periodPaint = Paint()
                ..color = color
                ..style = PaintingStyle.fill;
              
              canvas.drawRect(
                Rect.fromLTRB(startX.clamp(0.0, size.width), 0, endX.clamp(0.0, size.width), size.height),
                periodPaint,
              );
              
              // Draw period borders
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

    // Highlight selected period in edit mode with thicker borders and markers
    if (isEditMode && selectedPeriod != null) {
      final athleteIds = selectedPeriod!['athleteIds'] as List?;
      if (athleteIds != null && athleteIds.contains(athleteId)) {
        final athletes = selectedPeriod!['athletes'] as Map<String, dynamic>?;
        final athleteData = athletes?[athleteId] as Map<String, dynamic>?;
        
        if (athleteData != null) {
          // Use dragStart/dragEnd if available (maintained by didUpdateWidget)
          // Otherwise fall back to athleteData values
          var startSeconds = dragStart ?? (athleteData['startSeconds'] as num?)?.toDouble();
          var endSeconds = dragEnd ?? (athleteData['endSeconds'] as num?)?.toDouble();
          
          print('DEBUG: Paint - dragStart=$dragStart, dragEnd=$dragEnd, athleteData=(${{athleteData['startSeconds']}}, ${athleteData['endSeconds']})');
          print('DEBUG: Paint - using: ($startSeconds, $endSeconds)');
          
          if (startSeconds != null && endSeconds != null) {
            final startX = ((startSeconds - globalMinSeconds) / range) * size.width;
            final endX = ((endSeconds - globalMinSeconds) / range) * size.width;
            
            // Only draw markers and connecting lines when actively dragging
            if (draggingMarker != null) {
              // Determine marker color
              final markerColor = const Color.fromARGB(255, 255, 102, 0);
              
              // Draw connecting lines
              final linePaint = Paint()
                ..color = markerColor
                ..strokeWidth = 2
                ..style = PaintingStyle.stroke;
              canvas.drawLine(Offset(startX, 0), Offset(startX, size.height), linePaint);
              canvas.drawLine(Offset(endX, 0), Offset(endX, size.height), linePaint);
              
              // Draw bracket-style markers at start position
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
              
              // Draw bracket-style markers at end position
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

    // Draw drag selection (when adjusting markers)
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

    // Calculate velocity range for this athlete
    double maxVelocity = 0;
    for (final point in data) {
      final vel = (point['velocity'] as num).toDouble();
      if (vel > maxVelocity) maxVelocity = vel;
    }
    maxVelocity = maxVelocity.clamp(10.0, 35.0);

    // Draw velocity data as filled area graph
    final path = Path();
    final highSpeedPath = Path();
    bool pathStarted = false;
    bool highSpeedStarted = false;

    final highSpeedThreshold = 18.0; // km/h threshold for high speed
    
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

      // Track high speed segments
      if (velocity >= highSpeedThreshold) {
        if (!highSpeedStarted) {
          highSpeedPath.moveTo(x, size.height);
          highSpeedPath.lineTo(x, y);
          highSpeedStarted = true;
        } else {
          highSpeedPath.lineTo(x, y);
        }
      } else if (highSpeedStarted) {
        // Close the high speed section
        highSpeedPath.lineTo(x, size.height);
        highSpeedStarted = false;
      }
    }

    // Close paths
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

    // Draw the main velocity area (black)
    final basePaint = Paint()
      ..color = AppColors.cyan
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, basePaint);

    // Draw high speed areas (dark gray for contrast)
    final highSpeedPaint = Paint()
      ..color = Colors.red
      ..style = PaintingStyle.fill;
    canvas.drawPath(highSpeedPath, highSpeedPaint);

    // Draw hover line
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

  /// Draw bracket-style marker (triangle at top and bottom)
  void _drawBracketMarker(
    Canvas canvas,
    double x,
    double height,
    String type, // 'start' or 'end'
    Color color, {
    bool isDragging = false,
  }) {
    if (x < 0 || x > 5000) return; // Skip off-screen markers
    
    final trianglePaint = Paint()
      ..color = isDragging ? color : color.withOpacity(0.9)
      ..style = PaintingStyle.fill;
    
    // Draw triangle marker at top
    final topTrianglePath = Path();
    if (type == 'start') {
      // Right-pointing triangle for start marker
      topTrianglePath.moveTo(x, 0);
      topTrianglePath.lineTo(x + 10, 0);
      topTrianglePath.lineTo(x, 14);
      topTrianglePath.close();
    } else {
      // Left-pointing triangle for end marker
      topTrianglePath.moveTo(x, 0);
      topTrianglePath.lineTo(x - 10, 0);
      topTrianglePath.lineTo(x, 14);
      topTrianglePath.close();
    }
    canvas.drawPath(topTrianglePath, trianglePaint);
    
    // Draw triangle marker at bottom
    final bottomTrianglePath = Path();
    if (type == 'start') {
      // Right-pointing triangle for start marker
      bottomTrianglePath.moveTo(x, height);
      bottomTrianglePath.lineTo(x + 10, height);
      bottomTrianglePath.lineTo(x, height - 14);
      bottomTrianglePath.close();
    } else {
      // Left-pointing triangle for end marker
      bottomTrianglePath.moveTo(x, height);
      bottomTrianglePath.lineTo(x - 10, height);
      bottomTrianglePath.lineTo(x, height - 14);
      bottomTrianglePath.close();
    }
    canvas.drawPath(bottomTrianglePath, trianglePaint);
    
    // Draw border around triangles for emphasis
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
