 import 'dart:io';
  import 'package:path_provider/path_provider.dart';
  import 'package:sqflite/sqflite.dart';
  import 'package:path/path.dart';
  import 'gadget.dart';

  /// Local offline database.
  /// Stores gadgets and the solar component catalog on the device.
  class DatabaseHelper {
    static final DatabaseHelper _instance = DatabaseHelper._internal();
    factory DatabaseHelper() => _instance;

    static Database? _db;

    DatabaseHelper._internal();

    Future<Database> get db async {
      if (_db != null) return _db!;
      _db = await _initDb();
      return _db!;
    }

    Future<Database> _initDb() async {
      Directory documentsDir = await getApplicationDocumentsDirectory();
      String path = join(documentsDir.path, 'solar_app.db');

      return await openDatabase(
        path,
        version: 2,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
    }

    Future<void> _onCreate(Database db, int version) async {
      // Gadgets table (user-entered appliances)
      await db.execute('''
        CREATE TABLE gadgets(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          voltage REAL NOT NULL,
          current REAL NOT NULL,
          power REAL NOT NULL,
          hours_per_day REAL NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');

      // Component catalog table (panels, inverters, batteries, charge controllers)
      await db.execute('''
        CREATE TABLE components(
          id TEXT PRIMARY KEY,
          type TEXT NOT NULL,          -- 'panel', 'inverter', 'battery', 'charge_controller'
          brand TEXT NOT NULL,
          model TEXT NOT NULL,
          wattage REAL,                -- for panels and inverters
          voltage REAL,                -- operating voltage
          capacity_ah REAL,            -- for batteries
          price REAL DEFAULT 0,        -- optional pricing for quotations
          is_active INTEGER DEFAULT 1  -- 1 = show in dropdown, 0 = hidden
        )
      ''');

      // Seed the catalog with common international-standard models
      await db.insert('components', {
        'id': 'panel_001',
        'type': 'panel',
        'brand': 'Generic',
        'model': '300W Monocrystalline',
        'wattage': 300,
        'voltage': 18,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'panel_002',
        'type': 'panel',
        'brand': 'Generic',
        'model': '350W Monocrystalline',
        'wattage': 350,
        'voltage': 18,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'panel_003',
        'type': 'panel',
        'brand': 'Generic',
        'model': '400W Monocrystalline',
        'wattage': 400,
        'voltage': 18,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'panel_004',
        'type': 'panel',
        'brand': 'Generic',
        'model': '450W Monocrystalline',
        'wattage': 450,
        'voltage': 18,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'panel_005',
        'type': 'panel',
        'brand': 'Generic',
        'model': '550W Monocrystalline',
        'wattage': 550,
        'voltage': 18,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'inv_001',
        'type': 'inverter',
        'brand': 'Generic',
        'model': '1000W Pure Sine',
        'wattage': 1000,
        'voltage': 12,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'inv_002',
        'type': 'inverter',
        'brand': 'Generic',
        'model': '2000W Pure Sine',
        'wattage': 2000,
        'voltage': 12,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'inv_003',
        'type': 'inverter',
        'brand': 'Generic',
        'model': '3000W Pure Sine',
        'wattage': 3000,
        'voltage': 24,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'inv_004',
        'type': 'inverter',
        'brand': 'Generic',
        'model': '5000W Pure Sine',
        'wattage': 5000,
        'voltage': 48,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'bat_001',
        'type': 'battery',
        'brand': 'Generic',
        'model': '12V 100Ah Deep Cycle',
        'voltage': 12,
        'capacity_ah': 100,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'bat_002',
        'type': 'battery',
        'brand': 'Generic',
        'model': '12V 200Ah Deep Cycle',
        'voltage': 12,
        'capacity_ah': 200,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'bat_003',
        'type': 'battery',
        'brand': 'Generic',
        'model': '24V 200Ah Deep Cycle',
        'voltage': 24,
        'capacity_ah': 200,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'cc_001',
        'type': 'charge_controller',
        'brand': 'Generic',
        'model': '30A MPPT',
        'voltage': 12,
        'wattage': 400,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'cc_002',
        'type': 'charge_controller',
        'brand': 'Generic',
        'model': '60A MPPT',
        'voltage': 24,
        'wattage': 800,
        'price': 0,
      });
      await db.insert('components', {
        'id': 'cc_003',
        'type': 'charge_controller',
        'brand': 'Generic',
        'model': '100A MPPT',
        'voltage': 48,
        'wattage': 1500,
        'price': 0,
      });
    }

    Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
      // Future schema changes go here
    }

    // ---------- GADGETS ----------

    Future<int> insertGadget(Gadget g) async {
      final database = await db;
      return await database.insert('gadgets', {
        'id': g.id,
        'name': g.name,
        'voltage': g.voltage,
        'current': g.current,
        'power': g.power,
        'hours_per_day': g.hoursPerDay,
        'created_at': g.createdAt.toIso8601String(),
      });
    }

    Future<List<Gadget>> getGadgets() async {
      final database = await db;
      final maps = await database.query('gadgets', orderBy: 'created_at DESC');
      return List.generate(maps.length, (i) {
        return Gadget(
          id: maps[i]['id'] as String,
          name: maps[i]['name'] as String,
          voltage: maps[i]['voltage'] as double,
          current: maps[i]['current'] as double,
          power: maps[i]['power'] as double,
          hoursPerDay: maps[i]['hours_per_day'] as double,
          createdAt: DateTime.parse(maps[i]['created_at'] as String),
        );
      });
    }

    Future<int> updateGadget(Gadget g) async {
      final database = await db;
      return await database.update(
        'gadgets',
        {
          'name': g.name,
          'voltage': g.voltage,
          'current': g.current,
          'power': g.power,
          'hours_per_day': g.hoursPerDay,
          'created_at': g.createdAt.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [g.id],
      );
    }

    Future<int> deleteGadget(String id) async {
      final database = await db;
      return await database.delete('gadgets', where: 'id = ?', whereArgs: [id]);
    }

    // ---------- COMPONENTS ----------

    Future<List<Map<String, dynamic>>> getComponentsByType(String type) async {
      final database = await db;
      return await database.query(
        'components',
        where: 'type = ? AND is_active = 1',
        whereArgs: [type],
        orderBy: 'brand, model',
      );
    }

    Future<int> insertComponent(Map<String, dynamic> comp) async {
      final database = await db;
      return await database.insert('components', comp);
    }

    Future<int> updateComponent(Map<String, dynamic> comp) async {
      final database = await db;
      return await database.update(
        'components',
        comp,
        where: 'id = ?',
        whereArgs: [comp['id']],
      );
    }

    Future<int> deleteComponent(String id) async {
      final database = await db;
      return await database.delete('components', where: 'id = ?', whereArgs: [id]);
    }

    Future<void> close() async {
      final database = await db;
      database.close();
      _db = null;
    }
  }
