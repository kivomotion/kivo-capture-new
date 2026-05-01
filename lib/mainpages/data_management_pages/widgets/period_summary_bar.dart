import 'package:flutter/material.dart';
import 'package:kivomotion/global_data.dart';

class PeriodSummaryBar extends StatelessWidget {
  final List<Map<String, dynamic>> periods;
  final Map<String, dynamic>? selectedPeriod;
  final double globalMinSeconds;
  final double globalMaxSeconds;
  final Function(Map<String, dynamic>) onPeriodSelected;
  final bool isEditMode;
  final Function(Map<String, dynamic>)? onPeriodRenamed;
  final Function(Map<String, dynamic>)? onPeriodDeleted;
  final String? teamCutPeriodId; // Period ID that is in team cut mode
  final double? maxDrillListHeight; // Maximum height for scrollable drill list

  const PeriodSummaryBar({
    Key? key,
    required this.periods,
    required this.selectedPeriod,
    required this.globalMinSeconds,
    required this.globalMaxSeconds,
    required this.onPeriodSelected,
    this.isEditMode = false,
    this.onPeriodRenamed,
    this.onPeriodDeleted,
    this.teamCutPeriodId,
    this.maxDrillListHeight,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final range = globalMaxSeconds - globalMinSeconds;
    if (range <= 0 || periods.isEmpty) {
      return const SizedBox(height: 60);
    }
    
    // Arrange periods into rows for overlapping
    final List<List<Map<String, dynamic>>> periodRows = _arrangePeriodRows(periods);
    
    // Calculate height: period rows (32px each) + padding
    final periodRowHeight = 32.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SmallCenteredPanel(
          margin: EdgeInsets.all(8),
          padding: const EdgeInsets.all(4),
          color: AppColors.card,
          height: 60,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                
                return Stack(
                  children: [
                    // Period bars
                    ...periodRows.asMap().entries.expand((rowEntry) {
                      final rowIndex = rowEntry.key;
                      final rowPeriods = rowEntry.value;
                      
                      return rowPeriods.map((period) {
                        final startSeconds = _getPeriodStartSeconds(period);
                        final endSeconds = _getPeriodEndSeconds(period);
                        final startRatio = range > 0 ? (startSeconds - globalMinSeconds) / range : 0.0;
                        final endRatio = range > 0 ? (endSeconds - globalMinSeconds) / range : 0.0;
                        final left = startRatio * width;
                        final periodWidth = (endRatio - startRatio) * width;
                        final isSelected = selectedPeriod?['id'] == period['id'];
                        final isTeamCut = teamCutPeriodId != null && teamCutPeriodId == period['id'];
                        
                        final clampedLeft = left.clamp(0.0, width);
                        final availableWidth = (width - clampedLeft).clamp(40.0, double.infinity);
                        return Positioned(
                          left: clampedLeft,
                          top: rowIndex * periodRowHeight + 4,
                          width: periodWidth.clamp(40.0, availableWidth),
                          height: periodRowHeight - 8,
                          child: _PeriodBar(
                            period: period,
                            isSelected: isSelected,
                            isEditMode: isEditMode,
                            isTeamCut: isTeamCut,
                            onTap: () => onPeriodSelected(period),
                            onRename: onPeriodRenamed != null 
                                ? () => _showRenameDialog(context, period)
                                : null,
                            onDelete: onPeriodDeleted != null
                                ? () => _showDeleteDialog(context, period)
                                : null,
                          ),
                        );
                      });
                    }),
                  ],
                );
              },
            ),
          ),
        ),
        // Details table container
        SmallCenteredPanel(
          margin: EdgeInsets.all(8),
          color: AppColors.card,
          height: null,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header row (always visible)
                _buildHeaderRow(),
                const SizedBox(height: 8),
                // Period details rows - scrollable if maxDrillListHeight is set
                if (maxDrillListHeight != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxDrillListHeight!),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: periods.map((period) => _buildPeriodDetailRow(context, period)).toList(),
                      ),
                    ),
                  )
                else
                  ...periods.map((period) => _buildPeriodDetailRow(context, period)),
              ],
            ),
          ),
        ),
      ],
    );
  }
  
  Widget _buildHeaderRow() {
    const headerStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.bold,
      color: AppColors.card,
      letterSpacing: 0.5,
    );

    return SmallCenteredPanel(
      color: AppColors.black3,
      padding: EdgeInsets.all(8),
      margin: EdgeInsets.all(0),
      child: Row(
        children: [
          Expanded(
            flex: 1,
            child: Text('DRILL NAME', style: headerStyle),
          ),
          Expanded(
            flex: 1,
            child: Text('START TIME', style: headerStyle, textAlign: TextAlign.center,)
          ),
        Expanded(
          flex: 1,
          child: Text('END TIME', style: headerStyle, textAlign: TextAlign.center),
        ),
        Expanded(
          flex: 1,
          child: Text('DURATION', style: headerStyle, textAlign: TextAlign.center),
        ),
        if (isEditMode) const SizedBox(width: 40), // Space for edit button
      ],
      ),
    );
  }
  
  Widget _buildPeriodDetailRow(BuildContext context, Map<String, dynamic> period) {
    final startSeconds = _getPeriodStartSeconds(period);
    final endSeconds = _getPeriodEndSeconds(period);
    final duration = endSeconds - startSeconds;
    final isSelected = selectedPeriod?['id'] == period['id'];
    final isTeamCut = teamCutPeriodId != null && teamCutPeriodId == period['id'];
    
    // Determine colors based on state
    Color backgroundColor;
    Color textColor;
    
    if (isTeamCut && isEditMode) {
      backgroundColor = const Color(0xFFFF6600).withOpacity(0.2);
      textColor = Colors.black;
    } else if (isSelected && isEditMode) {
      backgroundColor = Colors.white.withOpacity(0.2);
      textColor = Colors.black;
    } else {
      backgroundColor = Colors.transparent;
      textColor = Colors.black.withOpacity(0.9);
    }
    
    final cellStyle = TextStyle(
      fontSize: 12,
      color: textColor,
      fontWeight: (isSelected || isTeamCut) && isEditMode ? FontWeight.w600 : FontWeight.normal,
    );
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 4.0),
      child: InkWell(
        onTap: () => onPeriodSelected(period),
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 1,
                child: Text(
                  period['name']?.toString() ?? 'Period',
                  style: cellStyle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Expanded(
                flex: 1,
                child: Text(
                  _formatTime(startSeconds),
                  style: cellStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                flex: 1,
                child: Text(
                  _formatTime(endSeconds),
                  style: cellStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                flex: 1,
                child: Text(
                  _formatDuration(duration),
                  style: cellStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              if (isEditMode)
                SizedBox(
                  width: 40,
                  child: IconButton(
                    icon: Icon(Icons.edit, size: 16, color: textColor),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => _showRenameDialog(context, period),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
  
  // Format seconds to MM:SS
  String _formatTime(double seconds) {
    final mins = (seconds / 60).floor();
    final secs = (seconds % 60).floor();
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
  
  // Format duration to show minutes and seconds
  String _formatDuration(double seconds) {
    final mins = (seconds / 60).floor();
    final secs = (seconds % 60).floor();
    if (mins > 0) {
      return '${mins}m ${secs}s';
    } else {
      return '${secs}s';
    }
  }

  // Helper to get period start time from athletes map
  double _getPeriodStartSeconds(Map<String, dynamic> period) {
    final athletes = period['athletes'] as Map<String, dynamic>?;
    if (athletes == null || athletes.isEmpty) return 0.0;
    
    double minStart = double.infinity;
    for (final athleteData in athletes.values) {
      final startSec = (athleteData['startSeconds'] as num?)?.toDouble();
      if (startSec != null && startSec < minStart) {
        minStart = startSec;
      }
    }
    return minStart == double.infinity ? 0.0 : minStart;
  }

  // Helper to get period end time from athletes map
  double _getPeriodEndSeconds(Map<String, dynamic> period) {
    final athletes = period['athletes'] as Map<String, dynamic>?;
    if (athletes == null || athletes.isEmpty) return 0.0;
    
    double maxEnd = 0.0;
    for (final athleteData in athletes.values) {
      final endSec = (athleteData['endSeconds'] as num?)?.toDouble();
      if (endSec != null && endSec > maxEnd) {
        maxEnd = endSec;
      }
    }
    return maxEnd;
  }

  /// Arrange periods into rows to handle overlapping
  List<List<Map<String, dynamic>>> _arrangePeriodRows(List<Map<String, dynamic>> periods) {
    if (periods.isEmpty) return [];
    
    // Sort periods by start time (extract from athletes map)
    final sortedPeriods = List<Map<String, dynamic>>.from(periods)
      ..sort((a, b) {
        final aStart = _getPeriodStartSeconds(a);
        final bStart = _getPeriodStartSeconds(b);
        return aStart.compareTo(bStart);
      });
    
    final List<List<Map<String, dynamic>>> rows = [];
    
    for (final period in sortedPeriods) {
      // Find a row where this period doesn't overlap
      bool placed = false;
      for (final row in rows) {
        bool overlaps = false;
        for (final existingPeriod in row) {
          if (_periodsOverlap(period, existingPeriod)) {
            overlaps = true;
            break;
          }
        }
        if (!overlaps) {
          row.add(period);
          placed = true;
          break;
        }
      }
      
      // If no row found, create a new one
      if (!placed) {
        rows.add([period]);
      }
    }
    
    return rows;
  }

  bool _periodsOverlap(Map<String, dynamic> a, Map<String, dynamic> b) {
    final aStart = _getPeriodStartSeconds(a);
    final aEnd = _getPeriodEndSeconds(a);
    final bStart = _getPeriodStartSeconds(b);
    final bEnd = _getPeriodEndSeconds(b);
    return aStart < bEnd && bStart < aEnd;
  }
  
  void _showRenameDialog(BuildContext context, Map<String, dynamic> period) {
    final controller = TextEditingController(text: period['name'] ?? '');
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Drill'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Drill Name',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (onPeriodDeleted != null) {
                _showDeleteDialog(context, period);
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.isNotEmpty) {
                final updatedPeriod = Map<String, dynamic>.from(period);
                updatedPeriod['name'] = controller.text;
                onPeriodRenamed?.call(updatedPeriod);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
  
  void _showDeleteDialog(BuildContext context, Map<String, dynamic> period) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Drill'),
        content: Text('Are you sure you want to delete "${period['name'] ?? 'this drill'}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              onPeriodDeleted?.call(period);
              Navigator.pop(ctx);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class _PeriodBar extends StatelessWidget {
  final Map<String, dynamic> period;
  final bool isSelected;
  final bool isEditMode;
  final bool isTeamCut; // Whether this period is in team cut mode
  final VoidCallback onTap;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  const _PeriodBar({
    required this.period,
    required this.isSelected,
    required this.isEditMode,
    required this.isTeamCut,
    required this.onTap,
    this.onRename,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    // Determine button colors based on state
    Color backgroundColor;
    Color borderColor;
    Color textColor;
    double borderWidth;
    
    if (isTeamCut && isEditMode) {
      // Team cut mode active - orange/amber color
      backgroundColor = const Color(0xFFFF6600); // Orange
      borderColor = const Color(0xFFFF6600);
      textColor = Colors.white;
      borderWidth = 2;
    } else{
      // Selected but not team cut - white
      backgroundColor = Colors.white;
      borderColor = Colors.white;
      textColor = const Color(0xFF1A202C);
      borderWidth = 2;
    }
    
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isEditMode ? onTap : () => _showRenameDialog(context),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: borderColor,
              width: borderWidth,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Center(
            child: Text(
              period['name']?.toString() ?? 'Period',
              style: TextStyle(
                color: textColor,
                fontSize: 11,
                fontWeight: (isSelected || isTeamCut) && isEditMode ? FontWeight.bold : FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
  
  void _showRenameDialog(BuildContext context) {
    // Just call the onRename callback which is wired to the parent's _showRenameDialog
    if (onRename != null) {
      onRename!();
    }
  }
}
