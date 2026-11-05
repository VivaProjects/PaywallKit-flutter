import 'dart:async';
import 'dart:io';

/// 可重新下载的页面资源、查询快照和历史归档共用磁盘预算。
final class WebPaywallDiskCache {
  static const capacityBytes = 300 * 1024 * 1024;
  static const maxIdleTime = Duration(days: 30);
  static final _roots = <String>{};
  static final _bases = <String>{};
  static final _excluded = <String>{};
  static final _users = <String, int>{};
  static final _accessed = <String, DateTime>{};
  static Future<void>? _running;
  static bool _requested = false;

  /// 只登记直接包含摘要包的目录；同一路径不重复统计。
  static void register(Directory directory) {
    _roots.add(directory.absolute.path);
    schedule();
  }

  /// 平台根目录还包含旧请求的查询及历史作用域，跨启动一并维护。
  static void registerBase(Directory directory) {
    _bases.add(directory.absolute.path);
    register(directory);
  }

  /// 专用兜底仓库由版本策略维护，不参与可重新下载缓存的淘汰。
  static void exclude(Directory directory) {
    _excluded.add(directory.absolute.path);
  }

  /// 在校验或下载前预留目标，文件扫描期间也不能删除在途包。
  static void retain(Directory directory) {
    final key = directory.absolute.path;
    _users[key] = (_users[key] ?? 0) + 1;
    _touch(directory);
  }

  /// 最后一次使用结束后重新计算闲置时间，并合并调度清理。
  static void release(Directory directory) {
    final key = directory.absolute.path;
    final count = (_users[key] ?? 1) - 1;
    if (count <= 0) {
      _users.remove(key);
    } else {
      _users[key] = count;
    }
    _touch(directory);
    schedule();
  }

  /// 使用记录不改变资源内容或摘要，失败不影响页面加载和关闭。
  static void _touch(Directory directory) {
    final key = directory.absolute.path;
    final now = DateTime.now();
    _accessed[key] = now;
    // 同步更新时间，保证释放与紧接着的淘汰检查之间没有异步空隙。
    try {
      final manifest = File('$key/package.json');
      if (FileSystemEntity.typeSync(manifest.path, followLinks: false) !=
              FileSystemEntityType.file ||
          directory.resolveSymbolicLinksSync() != key) return;
      manifest.setLastModifiedSync(now);
    } on FileSystemException {
      // 下载前目录尚不存在，发布后的租约归还会补写时间。
    }
  }

  /// 启动、下载完成及租约归还共用单个异步维护任务。
  static void schedule() {
    _requested = true;
    _running ??= Future<void>(() async {
      try {
        while (_requested) {
          _requested = false;
          await _prune();
        }
      } finally {
        _running = null;
      }
    }).catchError((Object _) {
      // 维护失败只影响磁盘回收，下一次缓存事件重试。
    });
  }

  /// 缓存包总量按物理目录计算，先过期、再按最久未使用顺序清理。
  static Future<void> _prune() async {
    final entries = <({Directory directory, int size, DateTime date})>[];
    final roots = {..._roots};
    for (final base in _bases.toList()) {
      for (final kind in ['query_snapshots', 'history']) {
        final parent = Directory('$base/$kind');
        if (!await parent.exists() ||
            await parent.resolveSymbolicLinks() != parent.absolute.path)
          continue;
        await for (final scope in parent.list(followLinks: false)) {
          if (scope is Directory &&
              RegExp(r'^[a-f0-9]{64}$').hasMatch(scope.path.split('/').last)) {
            roots.add('${scope.absolute.path}/packages');
          }
        }
      }
    }
    for (final path in roots) {
      if (_excluded.contains(path)) continue;
      try {
        await _scan(Directory(path), entries);
      } on FileSystemException {
        // 某个请求作用域已移除时仍继续检查其他目录。
      }
    }
    entries.sort((a, b) => a.date.compareTo(b.date));
    var total = entries.fold(0, (int sum, e) => sum + e.size);
    final cutoff = DateTime.now().subtract(maxIdleTime);
    for (final entry in entries) {
      if (entry.date.isAfter(cutoff) && total <= capacityBytes) continue;
      final trash = _quarantine(entry.directory, entry.date);
      if (trash == null) continue;
      try {
        await trash.delete(recursive: true);
        total -= entry.size;
      } on FileSystemException {
        // 已隔离目录留待下次回收，不删除新下载的原路径。
      }
    }
  }

  /// 枚举只接受真实摘要目录，容量包含所有嵌套素材文件。
  static Future<void> _scan(Directory root,
      List<({Directory directory, int size, DateTime date})> entries) async {
    if (!await root.exists() ||
        await root.resolveSymbolicLinks() != root.absolute.path) return;
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final name = entity.path.split('/').last;
      if (RegExp(r'^evicted-[a-f0-9]{64}-[0-9]+$').hasMatch(name)) {
        await entity.delete(recursive: true);
        continue;
      }
      if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(name)) continue;
      var size = 0;
      await for (final file
          in entity.list(recursive: true, followLinks: false)) {
        if (file is File) size += await file.length();
      }
      final stat = await File('${entity.path}/package.json').stat();
      if (stat.type != FileSystemEntityType.file) continue;
      final accessed = _accessed[entity.absolute.path];
      final date = accessed != null && accessed.isAfter(stat.modified)
          ? accessed
          : stat.modified;
      entries.add((directory: entity, size: size, date: date));
    }
  }

  /// 时间及租约复查与目录隔离同步完成，新读取不能插入删除窗口。
  static Directory? _quarantine(Directory directory, DateTime scannedDate) {
    final key = directory.absolute.path;
    if (_excluded.contains(directory.parent.absolute.path) ||
        _users.containsKey(key) ||
        (_accessed[key]?.isAfter(scannedDate) ?? false)) return null;
    try {
      final current = File('$key/package.json').lastModifiedSync();
      if (current.isAfter(scannedDate) ||
          directory.resolveSymbolicLinksSync() != key) return null;
      final name = key.split('/').last;
      final trash = directory.renameSync(
          '${directory.parent.path}/evicted-$name-${DateTime.now().microsecondsSinceEpoch}');
      _accessed.remove(key);
      return trash;
    } on FileSystemException {
      return null;
    }
  }
}
