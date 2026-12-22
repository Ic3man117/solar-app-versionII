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
// STATE
// ============================================================================

class WizardState {
  // Step 1: Site & Preset
  String clientName = '';
  String location = 'Harare';
  double peakSunHours = 5.2;
  double autonomyDays = 1.0;
  String preset = 'home_3kva'; // home_3kva | home_5kva | biz_8kva | custom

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
  double? quotePanelWp; // override panel wattage

  // Step 4: Quote
  String clientLocation = 'Harare';
  String clientPhone = '';

  // Calculated results (filled by _compute())
  SolarSystemDesign? design;
  Map<String, dynamic>? pricing;
}

// Inverter pricing (USD) — mirrors the fresh app's installer settings
const Map<double, double> _inverterPrices = {
  1.5: 290,
  3.0: 420,
  3.5: 480,
  5.0: 620,
  6.0: 760,
  8.0: 990,
  10.0: 1250,
  12.0: 1550,
};

const double _batteryUnitPriceLithium = 1050;
const double _batteryUnitPriceGel = 210;
const double _panelUnitPrice = 115;
const double _bosBasePrice = 280;
const double _laborPrice = 250;

double _roundUpInverter(double requiredW) {
  final sizes = [300, 500, 1000, 1500, 2000, 3000, 4000, 5000, 8000, 10000];
  for (final s in sizes) {
    if (s >= requiredW) return s.toDouble();
  }
  return 10000.0;
}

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

_QuotePricing _computePricing(SolarSystemDesign d, WizardState s) {
  final invSize = d.inverterSizeW;
  final invPrice = _inverterPrices[invSize] ?? 620.0;

  final batCfg = s.batteryChoice == 'lithium'
      ? _batteryUnitPriceLithium
      : _batteryUnitPriceGel;
  final batPrice = d.batteryQuantity * batCfg;

  final panelCount = d.panelQuantity;
  final panelPrice = panelCount * _panelUnitPrice;

  // BOS: base lump-sum (can be overridden by detailed BoQ later)
  final bosPrice = _bosBasePrice;

  final labor = _laborPrice;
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

  int _step = 1; // 1..4
  bool _isSaving = false;
  String _message = '';
  Color _messageColor = Colors.green;

  SolarSystemDesign? _design;
  _QuotePricing? _pricing;

  final _locations = [
    'Harare', 'Bulawayo', 'Mutare', 'Gweru', 'Kwekwe', 'Kadoma',
    'Chegutu', 'Chinhoyi', 'Masvingo', 'Marondera', 'Bindura',
    'Zvishavane', 'Victoria Falls', 'Kariba', 'Nyanga',
  ];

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
    setState(() {
      _message = msg;
      _messageColor = color;
    });
  }

  // ----------------------------------------------------------------
  // STEP 1 — preset profiles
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
  // Calculation (ports fresh-app sizing + SolarCalculator)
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
    final pricing = _computePricing(design, _state);

    setState(() {
      _design = design;
      _pricing = pricing;
    });
  }

  // ----------------------------------------------------------------
  // Save gadgets to SQLite + archive quote
  // ----------------------------------------------------------------
  Future<void> _saveGadgets() async {
    final db = await _db.db;
    // Clear existing gadgets (simple replace)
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

  Future<void> _saveQuoteToArchive() async {
    if (_design == null || _pricing == null) {
      _show('Calculate the system first (Step 3).', Colors.orange);
      return;
    }
    try {
      await _saveGadgets();
      final archive = await _db.getGadgets(); // reuse as archive marker
      if (mounted) {
        setState(() => _isSaving = true);
      }
      await Future.delayed(const Duration(milliseconds: 600));
      if (mounted) {
        setState(() => _isSaving = false);
        _show('Quote saved to offline archive (${archive.length} gadgets stored).', Colors.green);
      }
    } catch (e) {
      if (mounted) setState(() => _isSaving = false);
      _show('Save failed: $e', Colors.red);
    }
  }

  // ----------------------------------------------------------------
  // Build quote text (WhatsApp / copy)
  // ----------------------------------------------------------------
  String _buildQuoteText() {
    if (_design == null || _pricing == null) return 'No quote calculated yet.';
    final d = _design!;
    final p = _pricing!;
    final lines = <String>[];
    lines.add('SOLARQUOTE GUIDED — SYSTEM QUOTATION');
    lines.add('Generated: ${DateFormat('yyyy-MM-dd').format(DateTime.now())}');
    lines.add('Client: ${_state.clientName.isEmpty ? 'Client' : _state.clientName}');
    lines.add('Location: ${_state.clientLocation}');
    lines.add('');
    lines.add('DAILY DEMAND: ${d.totalDailyWh.toStringAsFixed(0)} Wh/day');
    lines.add('PEAK LOAD: ${d.totalAppliancePowerW.toStringAsFixed(0)} W');
    lines.add('RECOMMENDED INVERTER: ${d.inverterSizeW.toStringAsFixed(0)} W');
    lines.add(
        'BATTERY BANK: ${d.batteryQuantity} x 200Ah @ ${d.systemVoltage}V = ${d.batteryAh.toStringAsFixed(0)} Ah');
    lines.add(
        'PV ARRAY: ${d.panelQuantity} x 350W = ${d.totalPanelWattage.toStringAsFixed(0)} Wp');
    lines.add(
        'CHARGE CONTROLLER: ${d.chargeControllerAmps.toStringAsFixed(0)} A');
    lines.add('WIRE SIZE: ${d.wireSizeMm2.toStringAsFixed(1)} mm²');
    lines.add('');
    lines.add('PRICING (USD):');
    lines.add('  Inverter:      \$${p.inverterPrice.toStringAsFixed(0)}');
    lines.add('  Batteries:     \$${p.batteryPrice.toStringAsFixed(0)}');
    lines.add('  Panels:        \$${p.panelPrice.toStringAsFixed(0)}');
    lines.add('  BOS / Labor:   \$${(p.bosPrice + p.laborPrice).toStringAsFixed(0)}');
    lines.add('  ----------------');
    lines.add('  TOTAL:         \$${p.grandTotal.toStringAsFixed(0)}');
    return lines.join('\n');
  }

  // ----------------------------------------------------------------
  // UI helpers
  // ----------------------------------------------------------------
  Widget _stepButton(int n, String title, {bool done = false, bool active = false}) {
    return Expanded(
      child: ElevatedButton(
        onPressed: () => setState(() => _step = n),
        style: ElevatedButton.styleFrom(
          backgroundColor: active
              ? const Color(0xFFF59E0B)
              : (done ? const Color(0xFF047857) : Colors.grey.shade300),
          foregroundColor: active || done ? Colors.white : Colors.black87,
          padding: const EdgeInsets.symmetric(vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Text('$n. $title',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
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
        ],
      ),
      body: Column(
        children: [
          // Step nav (2x2 on phone)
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
                  decoration: const InputDecoration(labelText: 'Location (Zimbabwe)'),
                  value: _state.location,
                  items: _locations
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
                  onPressed: _step > 1 ? () => setState(() => _step--) : null,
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
  // STEP 2 — Appliances
  // ================================================================
  Widget _stepAppliances() {
    final totalW = _state.appliances
        .fold<double>(0, (sum, a) => sum + (a['watts'] as num).toDouble());
    final dailyKwh = _state.appliances.fold<double>(
        0, (sum, a) => sum + (a['watts'] as num).toDouble() * (a['hours'] as num).toDouble() / 1000);
    final invKw = (totalW * 1.25 / 1000).ceil().toDouble().clamp(3, 12);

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
          // Add appliance form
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
              Expanded(child: _metricTile('Daily Energy', '${dailyKwh.toStringAsFixed(2)} kWh')),
              Expanded(child: _metricTile('Suggested Inverter', '${invKw.toStringAsFixed(0)} kW')),
            ],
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

  void _addAppliance() {
    // handled via inline fields below in a dialog for simplicity
    _showApplianceDialog();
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
  // STEP 3 — System Fit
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
          const Text('Battery, PV & inverter sized from your appliance load. '
              'Tap any item to adjust for this quote.',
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
                const Text('1. Battery Bank Choice', style: TextStyle(fontWeight: FontWeight.bold)),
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
                const Text('2. Backup Buffer Level', style: TextStyle(fontWeight: FontWeight.bold)),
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
          // Recommendations
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('3. Recommended Components', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                _specRow('Inverter', '${d.inverterSizeW.toStringAsFixed(0)} W', 'Auto-sized from load + 25% margin'),
                _specRow('Battery Bank', '${d.batteryQuantity} × 200Ah @ ${d.systemVoltage}V', '${d.batteryAh.toStringAsFixed(0)} Ah bank'),
                _specRow('PV Array', '${d.panelQuantity} × 350W', '${d.totalPanelWattage.toStringAsFixed(0)} Wp total'),
                _specRow('Charge Controller', '${d.chargeControllerAmps.toStringAsFixed(0)} A', 'MPPT, 25% safety margin'),
                _specRow('Wire Size', '${d.wireSizeMm2.toStringAsFixed(1)} mm²', 'DC cable estimate'),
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
                        items: _locations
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
                        (_batteryUnitPriceLithium).toStringAsFixed(0),
                        p.batteryPrice.toStringAsFixed(0)),
                    _quoteRow('Solar Panels (350W)', d.panelQuantity.toString(),
                        _panelUnitPrice.toStringAsFixed(0), p.panelPrice.toStringAsFixed(0)),
                    _quoteRow('BOS & Protection', '1', _bosBasePrice.toStringAsFixed(0),
                        p.bosPrice.toStringAsFixed(0)),
                    _quoteRow('Installation Labor', '1', _laborPrice.toStringAsFixed(0),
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
}
