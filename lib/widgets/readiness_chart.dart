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

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:syncfusion_flutter_gauges/gauges.dart';

class ReadinessChart extends StatelessWidget {
  final void Function(int)? onMetricTap;
  final List<double>? values;

  const ReadinessChart({Key? key, this.onMetricTap, this.values}) : super(key: key);

  static const List<String> metricLabels = [
    // Keep order aligned with CarouselDisplay.radialLabels
    'Training\nLoad',
    'Heart Rate\nLoad',
    'Physical\nLoad',
    'Monotony',
    'Strain',
    'ASW',
    'ACWR',
  ];

  @override
  Widget build(BuildContext context) {
    final List<double> chartValues = values ?? List.filled(metricLabels.length, 50.0);
    return Column(
      children: [
        // First row: 3
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (int i = 0; i < 3 && i < metricLabels.length; i++)
              _buildRadialChart(i, chartValues[i]),
          ],
        ),
        SizedBox(height: 16),
        // Second row: 3
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (int i = 3; i < 6 && i < metricLabels.length; i++)
              _buildRadialChart(i, chartValues[i]),
          ],
        ),
        SizedBox(height: 16),
        // Last row: 1
        if (metricLabels.length >= 7)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildRadialChart(6, chartValues[6]),
            ],
          ),
      ],
    );
  }

  Color getBarColor(double percent) {
    if (percent <= 25) {
      return const Color.fromARGB(255, 255, 17, 0);
    } else if (percent <= 50) {
      return const Color.fromARGB(255, 255, 157, 0);
    } else if (percent <= 75) {
      return Colors.yellow;
    } else {
      return const Color.fromARGB(255, 11, 225, 19);
    }
  }

  Widget _buildRadialChart(int index, double value) {
    return GestureDetector(
      onTap: onMetricTap != null ? () => onMetricTap!(index) : null,
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: SingleReadinessRadialChart(index: index, value: value),
      ),
    );
  }
}

class SingleReadinessRadialChart extends StatelessWidget {
  final int index;
  final double value;
  final bool showLabel;
  const SingleReadinessRadialChart({Key? key, required this.index, required this.value, this.showLabel = true}) : super(key: key);

  Color getBarColor(double percent) {
    if (percent <= 25) {
      return const Color.fromARGB(255, 255, 17, 0);
    } else if (percent <= 50) {
      return const Color.fromARGB(255, 255, 157, 0);
    } else if (percent <= 75) {
      return Colors.yellow;
    } else {
      return const Color.fromARGB(255, 11, 225, 19);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 80.w.clamp(80, 250),
          height: 80.h.clamp(80, 250),
          child: SfRadialGauge(
            axes: <RadialAxis>[
              RadialAxis(
                minimum: 0,
                maximum: 100,
                showLabels: false,
                showTicks: false,
                axisLineStyle: AxisLineStyle(
                  thickness: 0.3,
                  cornerStyle: CornerStyle.bothCurve,
                  color: const Color.fromARGB(69, 255, 255, 255),
                  thicknessUnit: GaugeSizeUnit.factor,
                ),
                pointers: <GaugePointer>[
                  RangePointer(
                    value: value,
                    width: 0.3,
                    sizeUnit: GaugeSizeUnit.factor,
                    color: getBarColor(value),
                    cornerStyle: CornerStyle.bothCurve,
                  ),
                ],
                annotations: <GaugeAnnotation>[
                  GaugeAnnotation(
                    widget: Text(
                      '${value.toInt()}%',
                      style: TextStyle(color: Color.fromARGB(255, 255, 255, 255), fontWeight: FontWeight.bold, fontSize: 14.sp.clamp(14, 20)),
                    ),
                    angle: 90,
                    positionFactor: 0.1,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (showLabel) ...[
          const SizedBox(height: 6),
          Center(
            child: Text(
              ReadinessChart.metricLabels[index],
              style: TextStyle(color: Color.fromARGB(255, 255, 255, 255), fontWeight: FontWeight.bold, fontSize: 12.sp.clamp(12, 20)),
            ),
          ),
        ]
      ],
    );
  }
}