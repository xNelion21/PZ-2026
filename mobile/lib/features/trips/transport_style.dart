import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

class TransportStyle {
  static const car = TransportStyle._(
    'Samochód',
    Icons.directions_car_outlined,
    Color(0xFF1B5E45),
    StrokePattern.solid(),
  );
  static final train = TransportStyle._(
    'Pociąg',
    Icons.train_outlined,
    const Color(0xFF6B4C8A),
    StrokePattern.dashed(segments: const [14, 7]),
  );
  static final plane = TransportStyle._(
    'Samolot',
    Icons.flight,
    const Color(0xFF1F5F8B),
    StrokePattern.dashed(segments: const [6, 6]),
  );
  static const other = TransportStyle._(
    'Inny transport',
    Icons.more_horiz,
    Color(0xFF8A5A2B),
    StrokePattern.dotted(),
  );

  const TransportStyle._(this.label, this.icon, this.color, this.pattern);

  final String label;
  final IconData icon;
  final Color color;
  final StrokePattern pattern;

  static TransportStyle fromCode(String code) => switch (code) {
    'CAR' => car,
    'TRAIN' => train,
    'PLANE' => plane,
    _ => other,
  };
}
