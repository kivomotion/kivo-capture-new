import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:kivomotion/global_data.dart';
import 'package:syncfusion_flutter_gauges/gauges.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

class RadialChart extends StatelessWidget {
  final String label;
  final double value;
  final bool showLabel;
  final double min;
  final double max;
  final Color? color;
  final double size;
  final TextStyle? labelStyle;
  final TextStyle? valueStyle;
  final int? colorIndex;

  const RadialChart({
    Key? key,
    required this.label,
    required this.value,
    this.showLabel = true,
    this.min = 0,
    this.max = 100,
    this.color,
    this.size = 90,
    this.labelStyle,
    this.valueStyle,
    this.colorIndex,
  }) : super(key: key);

  Color getBarColor() {
    if (color != null) return color!;
    final colorList = [
      AppColors.purple,
      AppColors.pink,
      AppColors.green,
      AppColors.orange,
      AppColors.blue,
      AppColors.yellow,
      AppColors.red,
      AppColors.cyan,
      AppColors.cyan800,
    ];
    if (colorIndex != null && colorIndex! >= 0 && colorIndex! < colorList.length) {
      return colorList[colorIndex!];
    }
    colorList.shuffle();
    return colorList.first;
  }

  @override
  Widget build(BuildContext context) {
    final percent = ((value - min) / (max - min)) * 100;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        wirePanel(
          width: kIsWeb ? MediaQuery.of(context).size.width * 0.3 : MediaQuery.of(context).size.width * 0.3,
          height: kIsWeb ? (MediaQuery.of(context).size.width * 0.08): MediaQuery.of(context).size.width * 0.3,
          border: Border.all(color: Colors.transparent, width: 0),
          child: SfRadialGauge(
            axes: <RadialAxis>[
              RadialAxis(
                minimum: min,
                maximum: max,
                showLabels: false,
                showTicks: false,
                axisLineStyle: AxisLineStyle(
                  thickness: 0.2,
                  cornerStyle: CornerStyle.bothCurve,
                  color: const Color.fromARGB(255, 214, 214, 214),
                  thicknessUnit: GaugeSizeUnit.factor,
                ),
                pointers: <GaugePointer>[
                  RangePointer(
                    value: value,
                    width: 0.2,
                    sizeUnit: GaugeSizeUnit.factor,
                    color: getBarColor(),
                    cornerStyle: CornerStyle.bothCurve,
                  ),
                ],
                annotations: <GaugeAnnotation>[
                  GaugeAnnotation(
                    widget: Text(
                      '${value.toInt()}%',
                      style:
                          valueStyle ??
                          TextStyle(
                            color: AppColors.black1,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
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
              label,
              style:
                  labelStyle ??
                  TextStyle(
                    color: AppColors.black,
                    fontWeight: FontWeight.bold,
                    fontSize: 12.sp.clamp(12, 20),
                  ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ],
    );
  }
}
