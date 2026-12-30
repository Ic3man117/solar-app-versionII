  import 'package:intl/intl.dart';

  /// A single appliance/gadget the user wants to power.
  class Gadget {
    final String id;
    final String name;
    final double voltage;   // Volts (V)
    final double current;   // Amperes (A)
    final double power;     // Watts (W)
    final double hoursPerDay; // Usage hours per day
    final DateTime createdAt;

    Gadget({
      required this.id,
      required this.name,
      required this.voltage,
      required this.current,
      required this.power,
      required this.hoursPerDay,
      required this.createdAt,
    });

    /// Daily energy consumption in Watt-hours (Wh)
    double get dailyWh => power * hoursPerDay;

    /// Daily energy consumption in Amp-hours at device voltage (Ah)
    double get dailyAh => (power / voltage) * hoursPerDay;

    /// Create a copy with updated fields (useful for editing)
    Gadget copyWith({
      String? id,
      String? name,
      double? voltage,
      double? current,
      double? power,
      double? hoursPerDay,
      DateTime? createdAt,
    }) {
      return Gadget(
        id: id ?? this.id,
        name: name ?? this.name,
        voltage: voltage ?? this.voltage,
        current: current ?? this.current,
        power: power ?? this.power,
        hoursPerDay: hoursPerDay ?? this.hoursPerDay,
        createdAt: createdAt ?? this.createdAt,
      );
    }

    /// Format for display in lists
    String get displaySummary {
      final f = NumberFormat('#.##');
      return '$name • ${f.format(power)}W • ${f.format(hoursPerDay)}h/day • ${f.format(dailyWh)} Wh/day';
    }
  }
