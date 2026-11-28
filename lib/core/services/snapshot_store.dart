// 历史快照 / 日志 / 订单 / 离线遥测缓存 持久化
// （对应 iOS 版 NIO_Data 文档目录下的 vehicle.json / history.json / cached_*.json）

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/nio_extra_models.dart';

class SnapshotStore {
  SnapshotStore._();
  static final SnapshotStore shared = SnapshotStore._();

  Directory? _dir;
  List<NioVehicleSnapshot> _history = [];
  List<NioServiceOrder> _orders = [];
  List<NioFetchLogEntry> _logs = [];

  List<NioVehicleSnapshot> get history => List.unmodifiable(_history);
  List<NioServiceOrder> get orders => List.unmodifiable(_orders);
  List<NioFetchLogEntry> get logs => List.unmodifiable(_logs);

  Future<Directory> _dataDir() async {
    if (_dir != null) return _dir!;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}NIO_Data');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    _dir = dir;
    return dir;
  }

  Future<void> loadAll() async {
    _history = _readList('history.json', NioVehicleSnapshot.fromJson);
    _orders = _readList('orders.json', NioServiceOrder.fromJson);
    _logs = _readList('logs.json', NioFetchLogEntry.fromJson);
  }

  List<T> _readList<T>(String name, T Function(Map<String, dynamic>) fromJson) {
    try {
      final dir = _dir;
      if (dir == null) return [];
      final f = File('${dir.path}${Platform.pathSeparator}$name');
      if (!f.existsSync()) return [];
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().map(fromJson).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> _writeList(String name, List<Map<String, dynamic>> data) async {
    try {
      final dir = await _dataDir();
      final f = File('${dir.path}${Platform.pathSeparator}$name');
      await f.writeAsString(jsonEncode(data));
    } catch (_) {}
  }

  /// 追加车辆快照（去重 + 上限 2000 条）
  Future<void> appendSnapshot(NioVehicleSnapshot snap) async {
    final key = snap.snapshotKey;
    if (_history.isNotEmpty && _history.last.snapshotKey == key) return;
    _history.add(snap);
    if (_history.length > 2000) {
      _history = _history.sublist(_history.length - 2000);
    }
    await _writeList('history.json', _history.map((s) => s.toJson()).toList());
  }

  Future<void> saveOrders(List<NioServiceOrder> orders) async {
    _orders = orders;
    await _writeList('orders.json', orders.map((o) => o.toJson()).toList());
  }

  void appendLog(NioFetchLogEntry entry) {
    _logs.add(entry);
    if (_logs.length > 300) {
      _logs = _logs.sublist(_logs.length - 300);
    }
    _writeList('logs.json', _logs.map((l) => l.toJson()).toList());
  }

  Future<void> clearLogs() async {
    _logs = [];
    await _writeList('logs.json', []);
  }

  // MARK: - 深度遥测块离线缓存（对应 iOS 版 cached_*.json）

  Future<void> saveCachedBlock(String name, Map<String, dynamic> block) async {
    try {
      final dir = await _dataDir();
      final f = File('${dir.path}${Platform.pathSeparator}cached_$name.json');
      await f.writeAsString(jsonEncode(block));
    } catch (_) {}
  }

  Map<String, dynamic>? loadCachedBlockSync(String name) {
    try {
      final dir = _dir;
      if (dir == null) return null;
      final f = File('${dir.path}${Platform.pathSeparator}cached_$name.json');
      if (!f.existsSync()) return null;
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  Future<void> saveVehicleData(Map<String, dynamic> data) async {
    try {
      final dir = await _dataDir();
      final f = File('${dir.path}${Platform.pathSeparator}vehicle.json');
      await f.writeAsString(jsonEncode(data));
    } catch (_) {}
  }

  Map<String, dynamic>? loadVehicleDataSync() {
    try {
      final dir = _dir;
      if (dir == null) return null;
      final f = File('${dir.path}${Platform.pathSeparator}vehicle.json');
      if (!f.existsSync()) return null;
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  Future<void> saveCheckin(Map<String, dynamic> data) async {
    try {
      final dir = await _dataDir();
      final f = File('${dir.path}${Platform.pathSeparator}checkin.json');
      await f.writeAsString(jsonEncode(data));
    } catch (_) {}
  }

  Map<String, dynamic>? loadCheckinSync() {
    try {
      final dir = _dir;
      if (dir == null) return null;
      final f = File('${dir.path}${Platform.pathSeparator}checkin.json');
      if (!f.existsSync()) return null;
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }
}
