 import '../models/gadget.dart';

  /// Result of the solar system sizing calculation.
  class SolarSystemDesign {
    /// Total daily energy needed (Watt-hours)
    final double totalDailyWh;

    /// Total appliance power (Watts) - used for inverter sizing
    final double totalAppliancePowerW;

    /// Recommended system voltage (12, 24, or 48)
    final int systemVoltage;

    /// Battery bank size (Amp-hours at system voltage)
    final double batteryAh;

    /// Number of batteries needed
    final int batteryQuantity;

    /// Solar panel wattage needed (total array Watts)
    final double totalPanelWattage;

    /// Number of panels needed (based on selected panel wattage)
    final int panelQuantity;

    /// Inverter size needed (Watts)
    final double inverterSizeW;

    /// Charge controller size needed (Amps)
    final double chargeControllerAmps;

    /// Recommended wire size (mm²) - rough estimate
    final double wireSizeMm2;

    SolarSystemDesign({
      required this.totalDailyWh,
      required this.totalAppliancePowerW,
      required this.systemVoltage,
      required this.batteryAh,
      required this.batteryQuantity,
      required this.totalPanelWattage,
      required this.panelQuantity,
      required this.inverterSizeW,
      required this.chargeControllerAmps,
      required this.wireSizeMm2,
    });
  }

  /// Solar sizing calculator using international off-grid guidelines.
  class SolarCalculator {
    // Assumptions (can be adjusted per region)
    static const double sunHoursPerDay = 5.0;      // Average peak sun hours
    static const int daysAutonomy = 2;              // Days to run without sun
    static const double depthOfDischarge = 0.5;     // 50% max battery discharge
    static const double systemLosses = 0.85;        // 15% loss factor (cables, conversion, etc.)
    static const double inverterEfficiency = 0.90;  // 90% inverter efficiency

    /// Main calculation entry point.
    static SolarSystemDesign calculate(List<Gadget> gadgets) {
      if (gadgets.isEmpty) {
        return _emptyDesign();
      }

      // 1. Total daily energy consumption (Wh)
      double totalDailyWh = 0;
      double totalAppliancePowerW = 0;

      for (final g in gadgets) {
        totalDailyWh += g.dailyWh;
        totalAppliancePowerW += g.power;
      }

      // 2. System voltage based on load size
      int systemVoltage;
      if (totalAppliancePowerW <= 1000) {
        systemVoltage = 12;
      } else if (totalAppliancePowerW <= 3000) {
        systemVoltage = 24;
      } else {
        systemVoltage = 48;
      }

      // 3. Battery sizing
      // Energy needed from battery (accounting for inverter inefficiency)
      double batteryEnergyWh = totalDailyWh / inverterEfficiency;

      // Usable energy per battery bank (depth of discharge)
      double usableFraction = depthOfDischarge;

      // Required battery bank capacity in Wh
      double requiredBankWh = (batteryEnergyWh * daysAutonomy) / usableFraction;

      // Convert to Ah at system voltage
      double requiredBankAh = requiredBankWh / systemVoltage;

      // Determine battery quantity (assuming 200Ah batteries for bank sizing display)
      const double referenceBatteryAh = 200;
      int batteryQuantity = (requiredBankAh / referenceBatteryAh).ceil();
      if (batteryQuantity < 1) batteryQuantity = 1;

      // Actual Ah delivered by that quantity
      double actualBatteryAh = batteryQuantity * referenceBatteryAh;

      // 4. Solar panel sizing
      // Panels must recharge battery + cover daily use in available sun hours
      double energyToReplaceWh = batteryEnergyWh / systemLosses;

      double requiredPanelWattage = energyToReplaceWh / sunHoursPerDay;

      // Determine panel quantity (assuming 350W reference panel)
      const double referencePanelW = 350;
      int panelQuantity = (requiredPanelWattage / referencePanelW).ceil();
      if (panelQuantity < 1) panelQuantity = 1;

      double actualPanelWattage = panelQuantity * referencePanelW;

      // 5. Inverter sizing
      // Size for total appliance load + 25% safety margin
      double inverterSizeW = totalAppliancePowerW * 1.25;

      // Round up to common inverter sizes
      inverterSizeW = _roundUpInverter(inverterSizeW);

      // 6. Charge controller sizing
      // I = P / V, with 25% safety margin
      double chargeControllerAmps = (actualPanelWattage / systemVoltage) * 1.25;

      // 7. Wire size (rough estimate based on current)
      double maxCurrent = actualPanelWattage / systemVoltage;
      double wireSizeMm2 = _estimateWireSize(maxCurrent);

      return SolarSystemDesign(
        totalDailyWh: totalDailyWh,
        totalAppliancePowerW: totalAppliancePowerW,
        systemVoltage: systemVoltage,
        batteryAh: actualBatteryAh,
        batteryQuantity: batteryQuantity,
        totalPanelWattage: actualPanelWattage,
        panelQuantity: panelQuantity,
        inverterSizeW: inverterSizeW,
        chargeControllerAmps: chargeControllerAmps,
        wireSizeMm2: wireSizeMm2,
      );
    }

    static SolarSystemDesign _emptyDesign() {
      return SolarSystemDesign(
        totalDailyWh: 0,
        totalAppliancePowerW: 0,
        systemVoltage: 12,
        batteryAh: 0,
        batteryQuantity: 0,
        totalPanelWattage: 0,
        panelQuantity: 0,
        inverterSizeW: 0,
        chargeControllerAmps: 0,
        wireSizeMm2: 0,
      );
    }

    /// Round inverter size up to standard available sizes.
    static double _roundUpInverter(double requiredW) {
      final standardSizes = [300, 500, 1000, 1500, 2000, 3000, 4000, 5000, 8000, 10000];
      for (final size in standardSizes) {
        if (size >= requiredW) return size.toDouble();
      }
      return 10000.0;
    }

    /// Rough wire size estimate (mm²) based on DC current.
    static double _estimateWireSize(double maxCurrentAmps) {
      if (maxCurrentAmps <= 10) return 2.5;
      if (maxCurrentAmps <= 20) return 4;
      if (maxCurrentAmps <= 30) return 6;
      if (maxCurrentAmps <= 40) return 10;
      if (maxCurrentAmps <= 60) return 16;
      if (maxCurrentAmps <= 80) return 25;
      return 35;
    }
  }
