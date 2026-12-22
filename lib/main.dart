import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'models/gadget.dart';
import 'models/database_helper.dart';
import 'services/solar_calculator.dart';

void main() {
  runApp(const SolarQuoteApp());
}

class SolarQuoteApp extends StatelessWidget {
  const SolarQuoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SolarQuote Guided',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF047857),
          brightness: Brightness.light,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF064e3b),
          foregroundColor: Colors.white,
          elevation: 2,
        ),
        cardTheme: CardTheme(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.grey.shade50,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
        ),
      ),
      home: const QuoteWizardPage(),
    );
  }
}

// ============================================================================
// MODELS & STATE
// ============================================================================

/// Installer / company settings with editable USD pricing (mirrors fresh app settings modal).
class InstallerSettings {
  String companyName = 'Novatek Energy Solutions';
  String companyPhone = '+263 77 200 1234';
  String complianceNote = 'SAZ / ZERA-aligned installation';
  Map<double, double> inverterPrices = {
    1.5: 290,
    3.0: 420,
    3.5: 480,
    5.0: 620,
    6.0: 760,
    8.0: 990,
    10.0: 1250,
    12.0: 1550,
  };
  String batteryType = 'Lithium (LiFePO4)';
  double batteryVolt = 51.2;
  double batteryAh = 100;
  double batteryDoD = 85;
  double batteryUnitPrice = 1050;
  String panelTech = 'Monocrystalline';
  double panelWp = 550;
  double panelUnitPrice = 115;
  double panelVmp = 41.5;
  double bosBasePrice = 280;
  double laborPrice = 250;

  InstallerSettings copyWith({
    String? companyName,
    String? companyPhone,
    String? complianceNote,
    Map<double, double>? inverterPrices,
    String? batteryType,
    double? batteryVolt,
    double? batteryAh,
    double? batteryDoD,
    double? batteryUnitPrice,
    String? panelTech,
    double? panelWp,
    double? panelUnitPrice,
    double? panelVmp,
    double? bosBasePrice,
    double? laborPrice,
  }) {
    final c = InstallerSettings()
      ..companyName = companyName ?? this.companyName
      ..companyPhone = companyPhone ?? this.companyPhone
      ..complianceNote = complianceNote ?? this.complianceNote
      ..inverterPrices = inverterPrices ?? Map.from(this.inverterPrices)
      ..batteryType = batteryType ?? this.batteryType
      ..batteryVolt = batteryVolt ?? this.batteryVolt
      ..batteryAh = batteryAh ?? this.batteryAh
      ..batteryDoD = batteryDoD ?? this.batteryDoD
      ..batteryUnitPrice = batteryUnitPrice ?? this.batteryUnitPrice
      ..panelTech = panelTech ?? this.panelTech
      ..panelWp = panelWp ?? this.panelWp
      ..panelUnitPrice = panelUnitPrice ?? this.panelUnitPrice
      ..panelVmp = panelVmp ?? this.panelVmp
      ..bosBasePrice = bosBasePrice ?? this.bosBasePrice
      ..laborPrice = laborPrice ?? this.laborPrice;
    return c;
  }
}

/// A single BOS / protection line item (tap-to-edit in the detailed BoQ).
class BosItem {
  String id;
  String name;
  String ratingUnit;
  double ratingVal;
  double minRating;
  int qty;
  double unitPrice;
  String category; // rail, clamp, pvcable, dcbreaker, batbreaker, acbreaker, earth, custom

  BosItem({
    required this.id,
    required this.name,
    required this.ratingUnit,
    required this.ratingVal,
    required this.minRating,
    required this.qty,
    required this.unitPrice,
    required this.category,
  });

  double get lineTotal => qty * unitPrice;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'rating_unit': ratingUnit,
        'rating_val': ratingVal,
        'min_rating': minRating,
        'qty': qty,
        'unit_price': unitPrice,
        'category': category,
      };

  factory BosItem.fromMap(Map<String, dynamic> m) => BosItem(
        id: m['id'] as String,
        name: m['name'] as String,
        ratingUnit: m['rating_unit'] as String,
        ratingVal: (m['rating_val'] as num).toDouble(),
        minRating: (m['min_rating'] as num).toDouble(),
        qty: (m['qty'] as num).toInt(),
        unitPrice: (m['unit_price'] as num).toDouble(),
        category: m['category'] as String,
      );
}

/// A saved quote archive entry.
class QuoteArchiveEntry {
  String date;
  String client;
  String location;
  String spec;
  double totalUsd;
  String formattedText;

  QuoteArchiveEntry({
    required this.date,
    required this.client,
    required this.location,
    required this.spec,
    required this.totalUsd,
    required this.formattedText,
  });
}

// ============================================================================
// CONSTANTS
// ============================================================================

const List<String> _kLocations = [
  'Harare', 'Bulawayo', 'Mutare', 'Gweru', 'Kwekwe', 'Kadoma',
  'Chegutu', 'Chinhoyi', 'Masvingo', 'Marondera', 'Bindura',
  'Zvishavane', 'Victoria Falls', 'Kariba', 'Nyanga',
];

const Map<double, double> _kDefaultInverterPrices = {
  1.5: 290,
  3.0: 420,
  3.5: 480,
  5.0: 620,
  6.0: 760,
  8.0: 990,
  10.0: 1250,
  12.0: 1550,
};

const double _kBatteryUnitPriceLithium = 1050;
const double _kBatteryUnitPriceGel = 210;
const double _kPanelUnitPrice = 115;
const double _kBosBasePrice = 280;
const double _kLaborPrice = 250;

const List<double> _kStandardInverterSizes = [
  300, 500, 1000, 1500, 2000, 3000, 4000, 5000, 8000, 10000,
];

double _roundUpInverter(double requiredW) {
  for (final s in _kStandardInverterSizes) {
    if (s >= requiredW) return s.toDouble();
  }
  return 10000.0;
}

// ============================================================================
// CALCULATION LOGIC (ported from fresh app + SolarCalculator)
// ============================================================================

class _QuotePricing {
  final double inverterPrice;
  final double batteryPrice;
  final double panelPrice;
  final double bosPrice;
  final double laborPrice;
  final double grandTotal;
  _QuotePricing({
    required this.inverterPrice,
    required this.batteryPrice,
    required this.panelPrice,
    required this.bosPrice,
    required this.laborPrice,
    required this.grandTotal,
  });
}

_QuotePricing _computePricing(
  SolarSystemDesign d,
  WizardState s,
  InstallerSettings settings,
) {
  final invSize = d.inverterSizeW;
  final invPrice = settings.inverterPrices[invSize] ?? 620.0;

  final batUnitPrice =
      s.batteryChoice == 'lithium' ? settings.batteryUnitPrice : settings.batteryUnitPrice * 0.2;
  final batPrice = d.batteryQuantity * batUnitPrice;

  final panelCount = d.panelQuantity;
  final panelPrice = panelCount * settings.panelUnitPrice;

  final bosPrice = s.applyDetailedBos
      ? s.bosItems.fold<double>(0, (sum, it) => sum + it.lineTotal)
      : settings.bosBasePrice;

  final labor = settings.laborPrice;
  final grandTotal = invPrice + batPrice + panelPrice + bosPrice + labor;

  return _QuotePricing(
    inverterPrice: invPrice,
    batteryPrice: batPrice,
    panelPrice: panelPrice,
    bosPrice: bosPrice,
    laborPrice: labor,
    grandTotal: grandTotal,
  );
}

/// Build calculated BOS line items from system specs (mirrors fresh app buildCalculatedBosItems).
List<BosItem> _buildCalculatedBosItems(
  SolarSystemDesign d,
  double pvCurrentA,
  int pvStrings,
  double cableRunM,
) {
  final rails = (d.panelQuantity * 1.15 * 2 / 4.2).ceil().clamp(2, 100);
  final clamps = ((d.panelQuantity - pvStrings) * 2 + pvStrings * 4).clamp(4, 200);
  final pvCableM = (cableRunM * pvStrings).ceil().clamp(10, 500);

  final dcBreakerA =
      pvCurrentA <= 16 ? 20 : pvCurrentA <= 25 ? 32 : 40;
  final batBreakerA = d.inverterSizeW <= 3500 ? 100 : d.inverterSizeW <= 6000 ? 125 : 200;
  final acBreakerA = d.inverterSizeW <= 3500 ? 25 : d.inverterSizeW <= 6000 ? 40 : 63;

  return [
    BosItem(
      id: 'rails',
      name: '4.2m Anodized Alu Mounting Rail',
      ratingUnit: 'm/rail',
      ratingVal: 4.2,
      minRating: 2.0,
      qty: rails,
      unitPrice: 22,
      category: 'rail',
    ),
    BosItem(
      id: 'clamps',
      name: 'Mid & End Clamps + SS Bolts',
      ratingUnit: 'pcs',
      ratingVal: clamps.toDouble(),
      minRating: 4,
      qty: clamps,
      unitPrice: 2.5,
      category: 'clamp',
    ),
    BosItem(
      id: 'pvcable',
      name: '6mm² Twin PV Solar Cable',
      ratingUnit: 'm',
      ratingVal: pvCableM.toDouble(),
      minRating: 5,
      qty: pvCableM,
      unitPrice: 2.2,
      category: 'pvcable',
    ),
    BosItem(
      id: 'dcbus',
      name: 'PV Combiner + 1000V DC SPD + DC MCB',
      ratingUnit: 'A DC',
      ratingVal: dcBreakerA.toDouble(),
      minRating: pvCurrentA.ceilToDouble(),
      qty: pvStrings,
      unitPrice: 85,
      category: 'dcbreaker',
    ),
    BosItem(
      id: 'batmccb',
      name: 'Battery DC MCCB + Battery Cable Kit',
      ratingUnit: 'A DC',
      ratingVal: batBreakerA.toDouble(),
      minRating: d.inverterSizeW <= 3500 ? 80 : d.inverterSizeW <= 6000 ? 100 : 160,
      qty: 1,
      unitPrice: 65,
      category: 'batbreaker',
    ),
    BosItem(
      id: 'acdb',
      name: 'SAZ ZWS 767 AC DB + SPD + Changeover',
      ratingUnit: 'A AC',
      ratingVal: acBreakerA.toDouble(),
      minRating: d.inverterSizeW <= 3500 ? 20 : d.inverterSizeW <= 6000 ? 32 : 50,
      qty: 1,
      unitPrice: 95,
      category: 'acbreaker',
    ),
    BosItem(
      id: 'earth',
      name: '1.5m Copper Earth Spike + 16mm² + Conduit',
      ratingUnit: 'mm²',
      ratingVal: 16,
      minRating: 10,
      qty: 1,
      unitPrice: 45,
      category: 'earth',
    ),
  ];
}

/// Validate BOS safety (mirrors fresh app validateBosSafety).
List<String> _validateBosSafety(SolarSystemDesign calc, List<BosItem> items) {
  final issues = <String>[];
  for (final item in items) {
    final r = item.ratingVal;
    final minR = item.minRating;
    if (item.category == 'dcbreaker' && r < calc.chargeControllerAmps) {
      issues.add(
        '${item.name} is set to ${r.toStringAsFixed(0)}A DC, below the calculated PV array current of '
        '${calc.chargeControllerAmps.toStringAsFixed(1)}A DC. Risk of nuisance tripping or overheating.',
      );
    } else if (item.category == 'batbreaker' && minR > 0 && r < minR) {
      issues.add(
        '${item.name} is set to ${r.toStringAsFixed(0)}A DC, below the safe minimum (${minR.toStringAsFixed(0)}A DC) '
        'for a ${calc.inverterSizeW.toStringAsFixed(0)}W inverter.',
      );
    } else if (item.category == 'acbreaker' && minR > 0 && r < minR) {
      issues.add(
        '${item.name} is set to ${r.toStringAsFixed(0)}A AC, below SAZ ZWS 767 / BS 7671 protection requirement '
        '(${minR.toStringAsFixed(0)}A AC) for ${calc.inverterSizeW.toStringAsFixed(0)}W.',
      );
    } else if (minR > 0 && r < minR) {
      issues.add(
        '${item.name} (${r.toStringAsFixed(0)} ${item.ratingUnit}) is below safe minimum (${minR.toStringAsFixed(0)} ${item.ratingUnit}).',
      );
    }
  }
  return issues;
}

// ============================================================================
// WIZARD STATE
// ============================================================================

class WizardState {
  // Step 1: Site & Preset
  String clientName = '';
  String location = 'Harare';
  double peakSunHours = 5.2;
  double autonomyDays = 1.0;
  String preset = 'home_3kva';

  // Step 2: Appliances
  List<Map<String, dynamic>> appliances = [
    {'name': 'LED Lighting Circuit (x8)', 'watts': 80.0, 'hours': 6.0},
    {'name': 'Smart TV & Decoder', 'watts': 140.0, 'hours': 5.0},
    {'name': 'Refrigerator / Freezer', 'watts': 170.0, 'hours': 14.0},
    {'name': 'Wi-Fi Router & Workstations', 'watts': 65.0, 'hours': 8.0},
  ];

  // Step 3: System Fit
  String batteryChoice = 'lithium'; // lithium | gel
  String bufferChoice = 'standard'; // standard | extended
  double? quotePanelWp;
  bool applyDetailedBos = false;
  double bosCableRun = 25;
  List<BosItem> bosItems = [];

  // Step 4: Quote
  String clientLocation = 'Harare';
  String clientPhone = '';

  // Results
  SolarSystemDesign? design;
  _QuotePricing? pricing;
}

// ============================================================================
// MAIN WIZARD PAGE
// ============================================================================

class QuoteWizardPage extends StatefulWidget {
  const QuoteWizardPage({super.key});

  @override
  State<QuoteWizardPage> createState() => _QuoteWizardPageState();
}

class _QuoteWizardPageState extends State<QuoteWizardPage> {
  final _db = DatabaseHelper();
  final _state = WizardState();
  final _settings = InstallerSettings();

  int _step = 1;
  bool _isSaving = false;
  String _message = '';
  Color _messageColor = Colors.green;

  SolarSystemDesign? _design;
  _QuotePricing? _pricing;

  @override
  void initState() {
    super.initState();
    _loadGadgets();
  }

  Future<void> _loadGadgets() async {
    try {
      final gadgets = await _db.getGadgets();
      if (mounted && gadgets.isNotEmpty) {
        setState(() {
          _state.appliances = gadgets
              .map((g) => {
                    'name': g.name,
                    'watts': g.power,
                    'hours': g.hoursPerDay,
                    'id': g.id,
                  })
              .toList();
        });
      }
    } catch (e) {
      _show('Failed to load saved appliances: $e', Colors.red);
    }
  }

  void _show(String msg, Color color) {
    if (!mounted) return;
    setState(() {
      _message = msg;
      _messageColor = color;
    });
  }

  // ----------------------------------------------------------------
  // Step 1 presets
  // ----------------------------------------------------------------
  void _applyPreset(String key) {
    setState(() {
      _state.preset = key;
      if (key == 'home_3kva') {
        _state.appliances = [
          {'name': 'LED Lighting Circuit (x8)', 'watts': 80.0, 'hours': 6.0},
          {'name': 'Smart TV & Decoder', 'watts': 140.0, 'hours': 5.0},
          {'name': 'Refrigerator / Freezer', 'watts': 170.0, 'hours': 14.0},
          {'name': 'Wi-Fi Router & Workstations', 'watts': 65.0, 'hours': 8.0},
        ];
        _state.batteryChoice = 'lithium';
        _state.bufferChoice = 'standard';
      } else if (key == 'home_5kva') {
        _state.appliances = [
          {'name': 'Home Lighting & Security', 'watts': 150.0, 'hours': 8.0},
          {'name': 'Double Fridge / Freezer', 'watts': 280.0, 'hours': 16.0},
          {'name': 'Borehole Pump', 'watts': 1100.0, 'hours': 1.5},
          {'name': 'TV, Router & Cooling', 'watts': 260.0, 'hours': 7.0},
        ];
        _state.batteryChoice = 'lithium';
        _state.bufferChoice = 'standard';
      } else {
        _state.appliances = [
          {'name': 'Office PCs, POS & Printers', 'watts': 850.0, 'hours': 8.0},
          {'name': 'Commercial Lighting & HVAC', 'watts': 950.0, 'hours': 8.0},
          {'name': 'Network & Cold Storage', 'watts': 400.0, 'hours': 24.0},
        ];
        _state.batteryChoice = 'lithium';
        _state.bufferChoice = 'extended';
      }
    });
  }

  // ----------------------------------------------------------------
  // Calculation
  // ----------------------------------------------------------------
  void _compute() {
    final gadgets = _state.appliances
        .map((a) => Gadget(
              id: a['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
              name: a['name'],
              voltage: 230.0,
              current: 0.0,
              power: (a['watts'] as num).toDouble(),
              hoursPerDay: (a['hours'] as num).toDouble(),
              createdAt: DateTime.now(),
            ))
        .toList();

    final design = SolarCalculator.calculate(gadgets);

    // PV current & strings for BOS
    final panelWp = _state.quotePanelWp ?? _settings.panelWp;
    final pvRequiredWh = design.totalDailyWh * 1.25;
    final panelCount = (pvRequiredWh / (panelWp * 5.0)).ceil().clamp(2, 100);
    final pvStrings = panelCount >= 6 ? 2 : 1;
    const vmp = 41.5;
    final stringCurrentA = panelWp / vmp;
    final pvCurrentA = (stringCurrentA * pvStrings * 1.25);

    // Rebuild BOS items if not using detailed custom set
    if (!_state.applyDetailedBos || _state.bosItems.isEmpty) {
      _state.bosItems = _buildCalculatedBosItems(
        design, pvCurrentA, pvStrings, _state.bosCableRun,
      );
    }

    final pricing = _computePricing(design, _state, _settings);

    setState(() {
      _design = design;
      _pricing = pricing;
    });
  }

  // ----------------------------------------------------------------
  // Save gadgets to SQLite
  // ----------------------------------------------------------------
  Future<void> _saveGadgets() async {
    final db = await _db.db;
    await db.delete('gadgets');
    for (final a in _state.appliances) {
      await _db.insertGadget(Gadget(
        id: a['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
        name: a['name'],
        voltage: 230.0,
        current: 0.0,
        power: (a['watts'] as num).toDouble(),
        hoursPerDay: (a['hours'] as num).toDouble(),
        createdAt: DateTime.now(),
      ));
    }
  }

  // ----------------------------------------------------------------
  // Quote archive (SQLite gadgets as archive marker + local archive list)
  // ----------------------------------------------------------------
  final List<QuoteArchiveEntry> _archive = [];

  Future<void> _saveQuoteToArchive() async {
    if (_design == null || _pricing == null) {
      _show('Calculate the system first (Step 3).', Colors.orange);
      return;
    }
    try {
      await _saveGadgets();
      setState(() => _isSaving = true);
      await Future.delayed(const Duration(milliseconds: 600));

      final entry = QuoteArchiveEntry(
        date: DateFormat('yyyy-MM-dd').format(DateTime.now()),
        client: _state.clientName.isEmpty ? 'Client' : _state.clientName,
        location: _state.clientLocation,
        spec:
            '${_design!.batteryAh.toStringAsFixed(0)} Ah @ ${_design!.systemVoltage}V | ${_design!.totalPanelWattage.toStringAsFixed(0)} Wp',
        totalUsd: _pricing!.grandTotal,
        formattedText: _buildQuoteText(),
      );
      _archive.insert(0, entry);

      if (mounted) {
        setState(() => _isSaving = false);
        _show('Quote saved to offline archive.', Colors.green);
      }
    } catch (e) {
      if (mounted) setState(() => _isSaving = false);
      _show('Save failed: $e', Colors.red);
    }
  }

  void _deleteArchiveEntry(int idx) {
    setState(() => _archive.removeAt(idx));
    _show('Archived quote deleted.', Colors.orange);
  }

  // ----------------------------------------------------------------
  // Build quote text (WhatsApp / copy)
  // ----------------------------------------------------------------
  String _buildQuoteText() {
    if (_design == null || _pricing == null) return 'No quote calculated yet.';
    final d = _design!;
    final p = _pricing!;
    final s = _settings;
    final lines = <String>[];
    lines.add('SOLARQUOTE GUIDED — SYSTEM QUOTATION');
    lines.add('${s.companyName}');
    lines.add('Contact / WhatsApp: ${s.companyPhone}');
    lines.add('Generated: ${DateFormat('yyyy-MM-dd').format(DateTime.now())}');
    lines.add('Client: ${_state.clientName.isEmpty ? 'Client' : _state.clientName}');
    lines.add('Location: ${_state.clientLocation}');
    lines.add('Standard / Note: ${s.complianceNote}');
    lines.add('========================================');
    lines.add('Daily Demand: ${d.totalDailyWh.toStringAsFixed(0)} Wh/day (Peak: ${d.totalAppliancePowerW.toStringAsFixed(0)} W)');
    lines.add('Recommended Inverter: ${d.inverterSizeW.toStringAsFixed(0)} W');
    lines.add(
        'Battery Bank: ${d.batteryQuantity} x 200Ah @ ${d.systemVoltage}V = ${d.batteryAh.toStringAsFixed(0)} Ah');
    lines.add('PV Array: ${d.panelQuantity} x ${panelWpDisplay.toStringAsFixed(0)}W = ${d.totalPanelWattage.toStringAsFixed(0)} Wp');
    lines.add('Charge Controller: ${d.chargeControllerAmps.toStringAsFixed(0)} A');
    lines.add('Wire Size: ${d.wireSizeMm2.toStringAsFixed(1)} mm²');
    lines.add('BOS & Protection: DC breaker | AC breaker | SPD');
    lines.add('Installation Labor: \$${p.laborPrice.toStringAsFixed(0)}');
    lines.add('========================================');
    lines.add('ESTIMATED TOTAL: \$${p.grandTotal.toStringAsFixed(0)} USD');
    return lines.join('\n');
  }

  double get panelWpDisplay => _state.quotePanelWp ?? _settings.panelWp;

  // ----------------------------------------------------------------
  // UI helpers
  // ----------------------------------------------------------------
  Widget _stepButton(int n, String title,
      {bool done = false, bool active = false}) {
    return Expanded(
      child: ElevatedButton(
        onPressed: () => setState(() => _step = n),
        style: ElevatedButton.styleFrom(
          backgroundColor: active
              ? const Color(0xFFF59E0B)
              : (done ? const Color(0xFF047857) : Colors.grey.shade300),
          foregroundColor: active || done ? Colors.white : Colors.black87,
          padding: const EdgeInsets.symmetric(vertical: 10),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8)),
        ),
        child: Text('$n. $title',
            style: const TextStyle(
                fontWeight: FontWeight.bold, fontSize: 12)),
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Card(
      child: Padding(
        padding: padding ?? const EdgeInsets.all(16),
        child: child,
      ),
    );
  }

  Widget _metricTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Text(label,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SolarQuote Guided'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _compute,
            tooltip: 'Recalculate',
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: _showSettingsModal,
            tooltip: 'Installer Settings & Prices',
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    _stepButton(1, 'Site & Preset',
                        done: _step >= 1, active: _step == 1),
                    _stepButton(2, 'Appliances',
                        done: _step >= 2, active: _step == 2),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _stepButton(3, 'System Fit',
                        done: _step >= 3, active: _step == 3),
                    _stepButton(4, 'USD Quote',
                        done: _step >= 4, active: _step == 4),
                  ],
                ),
              ],
            ),
          ),
          Expanded(child: _buildStepContent()),
          if (_message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(_message,
                  style: TextStyle(color: _messageColor, fontSize: 12)),
            ),
        ],
      ),
    );
  }

  Widget _buildStepContent() {
    switch (_step) {
      case 1:
        return _stepSitePreset();
      case 2:
        return _stepAppliances();
      case 3:
        return _stepSystemFit();
      case 4:
        return _stepQuote();
      default:
        return const Center(child: Text('Invalid step'));
    }
  }

  // ================================================================
  // STEP 1 — Site & Preset
  // ================================================================
  Widget _stepSitePreset() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Client, Site & System Preset',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Select a Zimbabwe location, choose a baseline preset, '
              'and set solar/autonomy targets.',
              style: TextStyle(color: Colors.grey.shade600)),
          const SizedBox(height: 16),
          _card(
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Client / Project Name',
                    hintText: 'e.g. Chiedza Ncube — Borrowdale',
                  ),
                  onChanged: (v) => _state.clientName = v,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  decoration:
                      const InputDecoration(labelText: 'Location (Zimbabwe)'),
                  value: _state.location,
                  items: _kLocations
                      .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                      .toList(),
                  onChanged: (v) => _state.location = v ?? 'Harare',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: 'System Preset'),
                  value: _state.preset,
                  items: const [
                    DropdownMenuItem(
                        value: 'home_3kva',
                        child: Text('3 kVA Essential Home Backup')),
                    DropdownMenuItem(
                        value: 'home_5kva',
                        child: Text('5 kVA Family Home + Borehole Pump')),
                    DropdownMenuItem(
                        value: 'biz_8kva',
                        child: Text('8 kVA Commercial / Retail / Lodge')),
                    DropdownMenuItem(value: 'custom', child: Text('Custom Build')),
                  ],
                  onChanged: (v) {
                    if (v != null && v != 'custom') _applyPreset(v);
                    _state.preset = v;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Peak Sun Hours (PSH/day)',
                          hintText: '5.2',
                        ),
                        keyboardType: TextInputType.number,
                        onChanged: (v) {
                          final d = double.tryParse(v);
                          if (d != null) _state.peakSunHours = d;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Backup Autonomy (Days)',
                          hintText: '1.0',
                        ),
                        keyboardType: TextInputType.number,
                        onChanged: (v) {
                          final d = double.tryParse(v);
                          if (d != null) _state.autonomyDays = d;
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Back'),
                  onPressed: _step > 1
                      ? () => setState(() => _step--)
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Continue to Appliances'),
                  onPressed: () => setState(() => _step = 2),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ================================================================
  // STEP 2 — Appliances (+ Wattage Calculator)
  // ================================================================
  Widget _stepAppliances() {
    final totalW = _state.appliances
        .fold<double>(0, (sum, a) => sum + (a['watts'] as num).toDouble());
    final dailyKwh = _state.appliances.fold<double>(
        0,
        (sum, a) => sum +
            (a['watts'] as num).toDouble() * (a['hours'] as num).toDouble() /
                1000);
    final invKw =
        (totalW * 1.25 / 1000).ceil().toDouble().clamp(3, 12);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Appliance Load Schedule',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Add or adjust daily loads to compute connected wattage, '
              'daily kWh, and inverter capacity.',
              style: TextStyle(color: Colors.grey.shade600)),
          const SizedBox(height: 12),
          // Add appliance inline form
          _card(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Appliance',
                          hintText: 'e.g. Chest Freezer',
                        ),
                        onSubmitted: (_) => _addAppliance(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(labelText: 'Watts'),
                        keyboardType: TextInputType.number,
                        onSubmitted: (_) => _addAppliance(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(labelText: 'Hrs/Day'),
                        keyboardType: TextInputType.number,
                        onSubmitted: (_) => _addAppliance(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _addAppliance,
                      child: const Text('+ Add'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Appliance list
          if (_state.appliances.isEmpty)
            const Center(child: Text('No appliances added yet.'))
          else
            ...List.generate(_state.appliances.length, (i) {
              final a = _state.appliances[i];
              final wh = (a['watts'] as num) * (a['hours'] as num);
              return Card(
                child: ListTile(
                  title: Text(a['name']),
                  subtitle: Text(
                      '${a['watts']} W × ${a['hours']} h/day = ${wh.toStringAsFixed(0)} Wh/day'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () {
                      setState(() => _state.appliances.removeAt(i));
                    },
                  ),
                ),
              );
            }),
          const SizedBox(height: 12),
          // Metrics
          Row(
            children: [
              Expanded(child: _metricTile('Connected Load', '$totalW W')),
              Expanded(
                  child: _metricTile('Daily Energy',
                      '${dailyKwh.toStringAsFixed(2)} kWh')),
              Expanded(child: _metricTile('Suggested Inverter',
                  '${invKw.toStringAsFixed(0)} kW')),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const Text('Wattage Calculator (P = V × I × PF)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _modeButton('1-Phase AC (230V)', '1ph'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _modeButton('3-Phase AC (400V)', '3ph'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _modeButton('DC Circuit', 'dc'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(labelText: 'Voltage (V)'),
                        keyboardType: TextInputType.number,
                        controller: _calcVoltageCtrl,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(labelText: 'Current (A)'),
                        keyboardType: TextInputType.number,
                        controller: _calcCurrentCtrl,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        decoration: const InputDecoration(labelText: 'PF'),
                        value: _calcPF,
                        items: const [
                          DropdownMenuItem(value: '1.00', child: Text('1.00 Resistive')),
                          DropdownMenuItem(value: '0.90', child: Text('0.90 Standard AC')),
                          DropdownMenuItem(value: '0.82', child: Text('0.82 Motor')),
                          DropdownMenuItem(value: '0.75', child: Text('0.75 Fridge')),
                          DropdownMenuItem(value: 'NA', child: Text('N/A Direct W')),
                        ],
                        onChanged: (v) => setState(() => _calcPF = v!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(labelText: 'Appliance Name'),
                        controller: _calcNameCtrl,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(labelText: 'Hrs/Day'),
                        keyboardType: TextInputType.number,
                        controller: _calcHoursCtrl,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _addCalculatedAppliance,
                      child: const Text('+ Add to List'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Real Power: ',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('${_calcRealPower.toStringAsFixed(0)} W',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFF59E0B))),
                    const Spacer(),
                    const Text('Apparent Power: ',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('${_calcApparentPower.toStringAsFixed(0)} VA',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF047857))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Back to Site'),
                  onPressed: () => setState(() => _step = 1),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Continue to System Fit'),
                  onPressed: () => setState(() => _step = 3),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Calculator controllers & state
  String _calcCircuit = '1ph';
  String _calcPF = '0.90';
  final _calcVoltageCtrl = TextEditingController(text: '230');
  final _calcCurrentCtrl = TextEditingController(text: '0.5');
  final _calcNameCtrl = TextEditingController();
  final _calcHoursCtrl = TextEditingController(text: '5');

  double get _calcVoltage => double.tryParse(_calcVoltageCtrl.text) ?? 230;
  double get _calcCurrent => double.tryParse(_calcCurrentCtrl.text) ?? 0.5;
  double get _calcPFVal {
    if (_calcPF == 'NA') return 1.0;
    return double.tryParse(_calcPF) ?? 0.9;
  }

  double get _calcRealPower =>
      _calcVoltage * _calcCurrent * _calcPFVal;
  double get _calcApparentPower =>
      _calcVoltage * _calcCurrent;

  Widget _modeButton(String label, String mode) {
    final selected = _calcCircuit == mode;
    return OutlinedButton(
      onPressed: () => setState(() => _calcCircuit = mode),
      style: OutlinedButton.styleFrom(
        foregroundColor: selected ? const Color(0xFFF59E0B) : Colors.grey.shade700,
        side: BorderSide(
          color: selected ? const Color(0xFFF59E0B) : Colors.grey.shade300,
        ),
      ),
      child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }

  void _addAppliance() {
    _showApplianceDialog();
  }

  void _addCalculatedAppliance() {
    final name = _calcNameCtrl.text.trim();
    final hours = double.tryParse(_calcHoursCtrl.text) ?? 0;
    if (name.isEmpty || hours <= 0) {
      _show('Enter a valid name and hours.', Colors.orange);
      return;
    }
    setState(() {
      _state.appliances.add({
        'name': name,
        'watts': _calcRealPower,
        'hours': hours,
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
      });
      _calcNameCtrl.clear();
      _calcHoursCtrl.text = '5';
    });
    _show('Added $name to appliance list.', Colors.green);
  }

  void _showApplianceDialog() {
    final nameCtrl = TextEditingController();
    final wattsCtrl = TextEditingController();
    final hoursCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Appliance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 8),
            TextField(controller: wattsCtrl, decoration: const InputDecoration(labelText: 'Watts'), keyboardType: TextInputType.number),
            const SizedBox(height: 8),
            TextField(controller: hoursCtrl, decoration: const InputDecoration(labelText: 'Hours/Day'), keyboardType: TextInputType.number),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final w = double.tryParse(wattsCtrl.text);
              final h = double.tryParse(hoursCtrl.text);
              if (nameCtrl.text.isNotEmpty && w != null && h != null && w > 0 && h > 0) {
                setState(() {
                  _state.appliances.add({
                    'name': nameCtrl.text,
                    'watts': w,
                    'hours': h,
                    'id': DateTime.now().millisecondsSinceEpoch.toString(),
                  });
                });
                Navigator.pop(ctx);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  // ================================================================
  // STEP 3 — System Fit (with detailed BOS BoQ)
  // ================================================================
  Widget _stepSystemFit() {
    _compute();
    final d = _design;
    if (d == null) return const Center(child: CircularProgressIndicator());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Your Recommended Solar Setup',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Battery, PV & inverter sized from your appliance load.',
              style: TextStyle(color: Colors.grey.shade600)),
          const SizedBox(height: 12),
          // Live summary strip
          _card(
            child: Column(
              children: [
                _summaryCell('Total Daily Load', '${d.totalDailyWh.toStringAsFixed(0)} Wh/day'),
                _summaryCell('Recommended Inverter', '${d.inverterSizeW.toStringAsFixed(0)} W'),
                _summaryCell('System Voltage', '${d.systemVoltage} V'),
                _summaryCell('PV Array Current', '${d.chargeControllerAmps.toStringAsFixed(1)} A'),
                _summaryCell('Wire Size', '${d.wireSizeMm2.toStringAsFixed(1)} mm²'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Battery choice
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('1. Battery Bank Choice',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ListTile(
                  leading: Radio<String>(
                    value: 'lithium',
                    groupValue: _state.batteryChoice,
                    onChanged: (v) => setState(() => _state.batteryChoice = v!),
                  ),
                  title: const Text('Lithium LiFePO4 (Recommended)'),
                  subtitle: const Text('Higher DoD, long cycle life, fast recharge.'),
                ),
                ListTile(
                  leading: Radio<String>(
                    value: 'gel',
                    groupValue: _state.batteryChoice,
                    onChanged: (v) => setState(() => _state.batteryChoice = v!),
                  ),
                  title: const Text('Gel / Lead-Acid (Lower Upfront)'),
                  subtitle: const Text('Lower initial cost, 50% safe DoD.'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Buffer
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('2. Backup Buffer Level',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ListTile(
                  leading: Radio<String>(
                    value: 'standard',
                    groupValue: _state.bufferChoice,
                    onChanged: (v) => setState(() => _state.bufferChoice = v!),
                  ),
                  title: const Text('Standard Night Backup (1.0x)'),
                  subtitle: const Text('Covers evening & night outage loads.'),
                ),
                ListTile(
                  leading: Radio<String>(
                    value: 'extended',
                    groupValue: _state.bufferChoice,
                    onChanged: (v) => setState(() => _state.bufferChoice = v!),
                  ),
                  title: const Text('Extra Cloudy / Long Outage (1.5x)'),
                  subtitle: const Text('Adds 50% extra autonomy headroom.'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Panel wattage override
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('3. PV Panel Wattage (Override)',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: InputDecoration(
                          labelText: 'Panel Wp',
                          hintText: panelWpDisplay.toStringAsFixed(0),
                        ),
                        keyboardType: TextInputType.number,
                        onChanged: (v) {
                          final n = double.tryParse(v);
                          if (n != null && n >= 100 && n <= 800) {
                            _state.quotePanelWp = n;
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _state.bosItems = [];
                        });
                        _compute();
                        _show('Recalculated array & DC amperage.', Colors.green);
                      },
                      child: const Text('Recalc'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Recommendations
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('4. Recommended Components',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                _specRow('Inverter', '${d.inverterSizeW.toStringAsFixed(0)} W',
                    'Auto-sized from load + 25% margin'),
                _specRow('Battery Bank',
                    '${d.batteryQuantity} × 200Ah @ ${d.systemVoltage}V',
                    '${d.batteryAh.toStringAsFixed(0)} Ah bank'),
                _specRow('PV Array',
                    '${d.panelQuantity} × ${panelWpDisplay.toStringAsFixed(0)}W',
                    '${d.totalPanelWattage.toStringAsFixed(0)} Wp total'),
                _specRow('Charge Controller',
                    '${d.chargeControllerAmps.toStringAsFixed(0)} A',
                    'MPPT, 25% safety margin'),
                _specRow('Wire Size', '${d.wireSizeMm2.toStringAsFixed(1)} mm²',
                    'DC cable estimate'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Detailed BOS BoQ toggle
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('5. Detailed BOS & Protection BoQ',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    Switch(
                      value: _state.applyDetailedBos,
                      onChanged: (v) {
                        setState(() {
                          _state.applyDetailedBos = v;
                          if (v && _state.bosItems.isEmpty) {
                            _state.bosItems = _buildCalculatedBosItems(
                              d,
                              d.chargeControllerAmps,
                              d.panelQuantity >= 6 ? 2 : 1,
                              _state.bosCableRun,
                            );
                          }
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_state.applyDetailedBos) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          decoration: const InputDecoration(
                            labelText: 'Roof-to-Inverter Cable Run (m)',
                          ),
                          keyboardType: TextInputType.number,
                          controller: TextEditingController(
                              text: _state.bosCableRun.toStringAsFixed(0)),
                          onChanged: (v) {
                            final n = double.tryParse(v);
                            if (n != null && n >= 1) {
                              _state.bosCableRun = n;
                              _state.bosItems = _buildCalculatedBosItems(
                                d, d.chargeControllerAmps,
                                d.panelQuantity >= 6 ? 2 : 1, n,
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('Add BOS Line'),
                        onPressed: () {
                          setState(() {
                            _state.bosItems.add(BosItem(
                              id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                              name: 'Custom BOS / Protection Item',
                              ratingUnit: 'unit',
                              ratingVal: 1,
                              minRating: 0,
                              qty: 1,
                              unitPrice: 25,
                              category: 'custom',
                            ));
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text('Tap any rating to edit. Red = below safe minimum.',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                  const SizedBox(height: 8),
                  ...List.generate(_state.bosItems.length, (i) {
                    final item = _state.bosItems[i];
                    final calc = _design!;
                    final isUnsafe = (item.category == 'dcbreaker' &&
                        item.ratingVal < calc.chargeControllerAmps) ||
                        (item.category == 'batbreaker' &&
                            item.ratingVal < item.minRating) ||
                        (item.category == 'acbreaker' &&
                            item.ratingVal < item.minRating);
                    return Card(
                      color: isUnsafe ? Colors.red.shade50 : null,
                      child: ListTile(
                        title: Text(item.name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isUnsafe ? Colors.red.shade800 : null,
                            )),
                        subtitle: Text(
                          '${item.ratingVal.toStringAsFixed(0)} ${item.ratingUnit} × ${item.qty} = \$${item.lineTotal.toStringAsFixed(0)}',
                          style: TextStyle(
                            color: isUnsafe ? Colors.red.shade700 : null,
                          ),
                        ),
                        trailing: Row(
                          mainSize: MainSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit, size: 20),
                              onPressed: () => _editBosItem(i),
                              tooltip: 'Edit rating',
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                              onPressed: () {
                                setState(() => _state.bosItems.removeAt(i));
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('BOS Subtotal: ',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      Text('\$${_state.bosItems.fold<double>(0, (s, it) => s + it.lineTotal).toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, color: Color(0xFF047857))),
                      const Spacer(),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.autorenew),
                        label: const Text('Reset to Calculated'),
                        onPressed: () {
                          setState(() {
                            _state.bosItems = _buildCalculatedBosItems(
                              d, d.chargeControllerAmps,
                              d.panelQuantity >= 6 ? 2 : 1, _state.bosCableRun,
                            );
                          });
                          _show('BOS BoQ recalculated from system specs.', Colors.green);
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Back to Appliances'),
                  onPressed: () => setState(() => _step = 2),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.receipt_long),
                  label: const Text('Generate Client Quote'),
                  onPressed: () => setState(() => _step = 4),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _editBosItem(int idx) {
    final item = _state.bosItems[idx];
    final nameCtrl = TextEditingController(text: item.name);
    final ratingCtrl = TextEditingController(text: item.ratingVal.toStringAsFixed(0));
    final qtyCtrl = TextEditingController(text: item.qty.toString());
    final priceCtrl = TextEditingController(text: item.unitPrice.toStringAsFixed(0));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit BOS Item'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Item Name')),
            const SizedBox(height: 8),
            TextField(controller: ratingCtrl, decoration: InputDecoration(labelText: 'Rating (${item.ratingUnit})'), keyboardType: TextInputType.number),
            const SizedBox(height: 8),
            TextField(controller: qtyCtrl, decoration: const InputDecoration(labelText: 'Qty'), keyboardType: TextInputType.number),
            const SizedBox(height: 8),
            TextField(controller: priceCtrl, decoration: const InputDecoration(labelText: 'Unit Price (USD)'), keyboardType: TextInputType.number),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final r = double.tryParse(ratingCtrl.text);
              final q = int.tryParse(qtyCtrl.text);
              final p = double.tryParse(priceCtrl.text);
              if (r == null || q == null || p == null || r < 0 || q < 0 || p < 0) {
                _show('Enter valid values.', Colors.orange);
                return;
              }
              setState(() {
                item.name = nameCtrl.text.trim().isEmpty ? item.name : nameCtrl.text.trim();
                item.ratingVal = r;
                item.qty = q;
                item.unitPrice = p;
              });
              Navigator.pop(ctx);
              _show('BOS item updated.', Colors.green);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  Widget _summaryCell(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _specRow(String label, String value, String note) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold))),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
          const Spacer(),
          Text(note, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
        ],
      ),
    );
  }

  // ================================================================
  // STEP 4 — USD Quote
  // ================================================================
  Widget _stepQuote() {
    final p = _pricing;
    final d = _design;
    if (p == null || d == null) return const Center(child: Text('Calculate the system first.'));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Client Quotation Ready',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Prices in USD. Save, print, or share the quote offline.',
              style: TextStyle(color: Colors.grey.shade600)),
          const SizedBox(height: 12),
          // Client info
          _card(
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(labelText: 'Client Name'),
                  onChanged: (v) => _state.clientName = v,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        decoration: const InputDecoration(labelText: 'Town / Area'),
                        value: _state.clientLocation,
                        items: _kLocations
                            .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                            .toList(),
                        onChanged: (v) => _state.clientLocation = v ?? 'Harare',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(labelText: 'WhatsApp (optional)'),
                        onChanged: (v) => _state.clientPhone = v,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Quote table
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('System & Pricing Breakdown',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                DataTable(
                  columns: const [
                    DataColumn(label: Text('Item')),
                    DataColumn(label: Text('Qty'), numeric: true),
                    DataColumn(label: Text('Unit ($)'), numeric: true),
                    DataColumn(label: Text('Total ($)'), numeric: true),
                  ],
                  rows: [
                    _quoteRow('Inverter (${d.inverterSizeW.toStringAsFixed(0)} W)', '1',
                        p.inverterPrice.toStringAsFixed(0),
                        p.inverterPrice.toStringAsFixed(0)),
                    _quoteRow('Batteries (${d.batteryQuantity} × 200Ah)',
                        d.batteryQuantity.toString(),
                        (_settings.batteryUnitPrice).toStringAsFixed(0),
                        p.batteryPrice.toStringAsFixed(0)),
                    _quoteRow('Solar Panels (${panelWpDisplay.toStringAsFixed(0)}W)',
                        d.panelQuantity.toString(),
                        _settings.panelUnitPrice.toStringAsFixed(0),
                        p.panelPrice.toStringAsFixed(0)),
                    _quoteRow('BOS & Protection', '1', p.bosPrice.toStringAsFixed(0),
                        p.bosPrice.toStringAsFixed(0)),
                    _quoteRow('Installation Labor', '1', p.laborPrice.toStringAsFixed(0),
                        p.laborPrice.toStringAsFixed(0)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('TOTAL PACKAGE',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        Text('\$${p.grandTotal.toStringAsFixed(0)}',
                            style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF047857))),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Adjust System'),
                  onPressed: () => setState(() => _step = 3),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.save),
                  label: const Text('Save to Archive'),
                  onPressed: _isSaving ? null : _saveQuoteToArchive,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.print),
                  label: const Text('Print / PDF'),
                  onPressed: () => _showQuotePrintDialog(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.share),
                  label: const Text('Copy WhatsApp Quote'),
                  onPressed: () => _copyQuote(),
                ),
              ),
            ],
          ),
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  DataRow _quoteRow(String item, String qty, String unit, String total) {
    return DataRow(cells: [
      DataCell(Text(item)),
      DataCell(Text(qty)),
      DataCell(Text(unit)),
      DataCell(Text(total)),
    ]);
  }

  void _copyQuote() {
    final text = _buildQuoteText();
    if (text.contains('No quote')) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Quote text ready to share:\n\n$text')),
    );
  }

  void _showQuotePrintDialog() {
    final text = _buildQuoteText();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Offline Quote Sheet'),
        content: SizedBox(
          width: double.maxFinite,
          height: 300,
          child: Text(text),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ElevatedButton.icon(
            icon: const Icon(Icons.print),
            label: const Text('Print'),
            onPressed: () {
              Navigator.pop(ctx);
              _show('Printing not available offline — copy the text above instead.', Colors.orange);
            },
          ),
        ],
      ),
    );
  }

  // ================================================================
  // Installer Settings Modal
  // ================================================================
  void _showSettingsModal() {
    final companyCtrl = TextEditingController(text: _settings.companyName);
    final phoneCtrl = TextEditingController(text: _settings.companyPhone);
    final complianceCtrl = TextEditingController(text: _settings.complianceNote);
    final laborCtrl = TextEditingController(text: _settings.laborPrice.toStringAsFixed(0));
    final bosCtrl = TextEditingController(text: _settings.bosBasePrice.toStringAsFixed(0));
    final batPriceCtrl = TextEditingController(text: _settings.batteryUnitPrice.toStringAsFixed(0));
    final panelPriceCtrl = TextEditingController(text: _settings.panelUnitPrice.toStringAsFixed(0));
    final batVoltCtrl = TextEditingController(text: _settings.batteryVolt.toStringAsFixed(1));
    final batAhCtrl = TextEditingController(text: _settings.batteryAh.toStringAsFixed(0));
    final batDoDCtrl = TextEditingController(text: _settings.batteryDoD.toStringAsFixed(0));
    final panelWpCtrl = TextEditingController(text: _settings.panelWp.toStringAsFixed(0));
    final panelVmpCtrl = TextEditingController(text: _settings.panelVmp.toStringAsFixed(1));

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Installer Settings & USD Price List'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: companyCtrl,
                        decoration: const InputDecoration(labelText: 'Company Name'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: phoneCtrl,
                        decoration: const InputDecoration(labelText: 'WhatsApp / Phone'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: complianceCtrl,
                  decoration: const InputDecoration(labelText: 'Compliance / Technical Note'),
                ),
                const SizedBox(height: 12),
                const Text('Inverter Prices (USD $)',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _settings.inverterPrices.entries.map((e) {
                    return ChoiceChip(
                      label: Text('${e.key.toStringAsFixed(1)}kVA: \$${e.value.toStringAsFixed(0)}'),
                      selected: false,
                      onSelected: (_) {},
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: batPriceCtrl,
                        decoration: const InputDecoration(labelText: 'Battery Unit Price (USD)'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: panelPriceCtrl,
                        decoration: const InputDecoration(labelText: 'Panel Unit Price (USD)'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: bosCtrl,
                        decoration: const InputDecoration(labelText: 'BOS Base Lump-Sum (USD)'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: laborCtrl,
                        decoration: const InputDecoration(labelText: 'Installation Labor (USD)'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: batVoltCtrl,
                        decoration: const InputDecoration(labelText: 'Battery Voltage (V)'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: batAhCtrl,
                        decoration: const InputDecoration(labelText: 'Battery Ah'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: batDoDCtrl,
                        decoration: const InputDecoration(labelText: 'DoD %'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: panelWpCtrl,
                        decoration: const InputDecoration(labelText: 'Panel Wp'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: panelVmpCtrl,
                        decoration: const InputDecoration(labelText: 'Panel Vmp (V)'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _settings.companyName = companyCtrl.text.trim().isEmpty
                    ? _settings.companyName
                    : companyCtrl.text.trim();
                _settings.companyPhone = phoneCtrl.text.trim();
                _settings.complianceNote = complianceCtrl.text.trim();
                _settings.batteryUnitPrice = double.tryParse(batPriceCtrl.text) ?? _settings.batteryUnitPrice;
                _settings.panelUnitPrice = double.tryParse(panelPriceCtrl.text) ?? _settings.panelUnitPrice;
                _settings.bosBasePrice = double.tryParse(bosCtrl.text) ?? _settings.bosBasePrice;
                _settings.laborPrice = double.tryParse(laborCtrl.text) ?? _settings.laborPrice;
                _settings.batteryVolt = double.tryParse(batVoltCtrl.text) ?? _settings.batteryVolt;
                _settings.batteryAh = double.tryParse(batAhCtrl.text) ?? _settings.batteryAh;
                _settings.batteryDoD = double.tryParse(batDoDCtrl.text) ?? _settings.batteryDoD;
                _settings.panelWp = double.tryParse(panelWpCtrl.text) ?? _settings.panelWp;
                _settings.panelVmp = double.tryParse(panelVmpCtrl.text) ?? _settings.panelVmp;
              });
              Navigator.pop(ctx);
              _show('Installer settings saved.', Colors.green);
            },
            child: const Text('Save Settings'),
          ),
        ],
      ),
    );
  }
}
