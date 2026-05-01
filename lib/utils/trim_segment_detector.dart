// Copyright (c) 2025 Kivo Motion Team.
// All rights reserved.
//
// This file is part of the Kivo Motion project.  
// Unauthorized copying of this file, via any medium is strictly prohibited.  
// Proprietary and confidential.
//
// Written by Emmanuel Despi, 2025.
// Change Log - 
// 2025-02-03 Initial Creation - Extracted from mobile manual trim session page

/// Utility class for detecting activity segments from GPS velocity data.
/// 
/// This uses the same algorithm as the mobile app's manual trim feature:
/// - Velocity threshold: 5.0 km/h (converted to m/s internally if needed)
/// - Gap threshold: 120 seconds of inactivity to close a segment
/// - Continues recording during brief dips below threshold
class TrimSegmentDetector {
  /// Velocity threshold in km/h to consider as "active"
  static const double velocityThresholdKmh = 5.0;
  
  /// Minimum gap in seconds of inactivity to close a segment
  static const int minGapSeconds = 120;
  
  /// Detect segments from a list of GPS data rows.
  /// 
  /// [rows] - List of maps containing 'seconds' and 'velocity' keys.
  /// [velocityKey] - The key name for velocity in the row data (default: 'velocity')
  /// [secondsKey] - The key name for seconds/time in the row data (default: 'seconds')
  /// [velocityInKmh] - If true (default), velocity values are already in km/h.
  ///                   If false, velocity values are in m/s and will be converted to km/h.
  /// 
  /// Returns a list of segment maps with:
  /// - 'id': Unique segment identifier
  /// - 'name': Default segment name
  /// - 'startSeconds': Start time in seconds
  /// - 'endSeconds': End time in seconds
  /// - 'duration': Duration in seconds
  /// - 'dataPoints': Number of data points in segment
  /// - 'data': List of row data within the segment
  static List<Map<String, dynamic>> detectSegments(
    List<Map<String, dynamic>> rows, {
    String velocityKey = 'velocity',
    String secondsKey = 'seconds',
    bool velocityInKmh = true,
  }) {
    if (rows.isEmpty) return [];
    
    // If velocity is in m/s, convert to km/h (1 m/s = 3.6 km/h)
    // If velocity is already in km/h, no conversion needed
    final double velocityMultiplier = velocityInKmh ? 1.0 : 3.6;
    
    List<Map<String, dynamic>> segments = [];
    List<Map<String, dynamic>> currentPeriod = [];
    double? lastActiveSec;
    bool inSegment = false;
    int segmentIndex = 0;
    
    for (int i = 0; i < rows.length; i++) {
      final row = rows[i];
      final double? seconds = _toDouble(row[secondsKey]);
      final double? velocity = _toDouble(row[velocityKey]);
      
      if (seconds == null || velocity == null) continue;
      
      // Convert velocity to km/h for comparison (or use as-is if already km/h)
      final double velocityKmh = velocity * velocityMultiplier;
      
      // Enter segment when crossing threshold (km/h)
      if (!inSegment && velocityKmh > velocityThresholdKmh) {
        inSegment = true;
        currentPeriod = [];
        lastActiveSec = seconds;
      }
      
      if (inSegment) {
        // Always record rows while inside a segment, even if speed dips below threshold
        currentPeriod.add(row);
        
        // Refresh last active time when above threshold (km/h)
        if (velocityKmh > velocityThresholdKmh) {
          lastActiveSec = seconds;
        }
        
        // Close segment after sustained inactivity below threshold
        if (lastActiveSec != null && (seconds - lastActiveSec) > minGapSeconds) {
          if (currentPeriod.isNotEmpty) {
            // Find actual start and end from the period data
            final startSec = _toDouble(currentPeriod.first[secondsKey]) ?? 0.0;
            final endSec = _toDouble(currentPeriod.last[secondsKey]) ?? 0.0;
            
            segments.add({
              'id': 'segment_${segmentIndex + 1}',
              'name': 'Segment ${segmentIndex + 1}',
              'startSeconds': startSec,
              'endSeconds': endSec,
              'duration': endSec - startSec,
              'dataPoints': currentPeriod.length,
              'data': List<Map<String, dynamic>>.from(currentPeriod),
            });
            segmentIndex++;
          }
          currentPeriod = [];
          inSegment = false;
          lastActiveSec = null;
        }
      }
    }
    
    // Add trailing open segment
    if (inSegment && currentPeriod.isNotEmpty) {
      final startSec = _toDouble(currentPeriod.first[secondsKey]) ?? 0.0;
      final endSec = _toDouble(currentPeriod.last[secondsKey]) ?? 0.0;
      
      segments.add({
        'id': 'segment_${segmentIndex + 1}',
        'name': 'Segment ${segmentIndex + 1}',
        'startSeconds': startSec,
        'endSeconds': endSec,
        'duration': endSec - startSec,
        'dataPoints': currentPeriod.length,
        'data': List<Map<String, dynamic>>.from(currentPeriod),
      });
    }
    
    return segments;
  }
  
  /// Detect segments and return only metadata (without the full data array).
  /// 
  /// This is useful when you don't need the actual data points in the segment,
  /// just the time boundaries. The web trimming page uses this for display
  /// while keeping the full row data separate.
  static List<Map<String, dynamic>> detectSegmentMetadata(
    List<Map<String, dynamic>> rows, {
    String velocityKey = 'velocity',
    String secondsKey = 'seconds',
    bool velocityInKmh = true,
  }) {
    final segments = detectSegments(
      rows,
      velocityKey: velocityKey,
      secondsKey: secondsKey,
      velocityInKmh: velocityInKmh,
    );
    
    // Return only metadata without the 'data' array
    return segments.map((seg) {
      return {
        'id': seg['id'],
        'name': seg['name'],
        'startSeconds': seg['startSeconds'],
        'endSeconds': seg['endSeconds'],
        'duration': seg['duration'],
        'dataPoints': seg['dataPoints'],
      };
    }).toList();
  }
  
  /// Filter rows to get only those within a time range.
  /// 
  /// Useful for extracting data for a specific segment after editing boundaries.
  static List<Map<String, dynamic>> filterRowsByTimeRange(
    List<Map<String, dynamic>> rows,
    double startSeconds,
    double endSeconds, {
    String secondsKey = 'seconds',
  }) {
    return rows.where((row) {
      final sec = _toDouble(row[secondsKey]);
      if (sec == null) return false;
      return sec >= startSeconds && sec <= endSeconds;
    }).toList();
  }
  
  /// Convert dynamic value to double
  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    try {
      return double.parse(v.toString().trim());
    } catch (_) {
      return null;
    }
  }
}
