// 凭证配置页（对应 iOS 版 IOSNIOConfigView + NIOConfigBackupView + 主题选择）

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/credential_push_server.dart';
import '../../core/services/credential_store.dart';
import '../../core/services/nio_service.dart';
import '../../core/services/smart_parse.dart';
import '../../core/theme/anime_theme_token.dart';
import 'theme_picker_sheet.dart';

class NioConfigView extends StatefulWidget {
  const NioConfigView({super.key});

  @override
  State<NioConfigView> createState() => _NioConfigViewState();
}

class _NioConfigViewState extends State<NioConfigView> {
  final creds = CredentialStore.shared;
  final service = NioService.shared;

  late TextEditingController _tokenCtl;
  late TextEditingController _apiUrlCtl;
  late TextEditingController _vehicleIdCtl;
  late TextEditingController _deviceIdCtl;
  late TextEditingController _secretCtl;
  late TextEditingController _algoCtl;
  late TextEditingController _changeUrlCtl;
  late TextEditingController _changeTokenCtl;
  late TextEditingController _checkinUrlCtl;
  late TextEditingController _checkinTokenCtl;

  @override
  void initState() {
    super.initState();
    _tokenCtl = TextEditingController(text: creds.vehicleToken);
    _apiUrlCtl = TextEditingController(text: creds.vehicleApiURL);
    _vehicleIdCtl = TextEditingController(text: creds.vehicleId);
    _deviceIdCtl = TextEditingController(text: creds.deviceId);
    _secretCtl = TextEditingController(text: creds.vehicleSignSecret);
    _algoCtl = TextEditingController(text: creds.vehicleSignAlgo);
    _changeUrlCtl = TextEditingController(text: creds.changeURL);
    _changeTokenCtl = TextEditingController(text: creds.changeToken);
    _checkinUrlCtl = TextEditingController(text: creds.checkinURL);
    _checkinTokenCtl = TextEditingController(text: creds.checkinToken);
  }

  @override
  void dispose() {
    for (final c in [_tokenCtl, _apiUrlCtl, _vehicleIdCtl, _deviceIdCtl, _secretCtl,
      _algoCtl, _changeUrlCtl, _changeTokenCtl, _checkinUrlCtl, _checkinTokenCtl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveAll() async {
    await creds.saveVehicleFields(
      token: _tokenCtl.text.trim(),
      apiURL: _apiUrlCtl.text.trim(),
      vehicleId_: _vehicleIdCtl.text.trim(),
      deviceId_: _deviceIdCtl.text.trim(),
      signSecret: _secretCtl.text.trim(),
      signAlgo: _algoCtl.text.trim(),
      changeURL_: _changeUrlCtl.text.trim(),
      changeToken_: _changeTokenCtl.text.trim(),
      checkinURL_: _checkinUrlCtl.text.trim(),
      checkinToken_: _checkinTokenCtl.text.trim(),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('凭证已保存', style: TextStyle(color: nioPaint.text)),
            backgroundColor: nioPaint.cardBackground),
      );
    }
  }

  /// 智能填充（剪贴板 / 手动输入）
  Future<void> _smartFill() async {
    var text = '';
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      text = data?.text ?? '';
    } catch (_) {}
    if (text.trim().isEmpty) {
      if (!mounted) return;
      _showInputDialog();
      return;
    }
    await _applySmartText(text);
  }

  Future<void> _showInputDialog() async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: nioPaint.cardBackground,
        title: Text('智能填充', style: TextStyle(color: nioPaint.text)),
        content: TextField(
          controller: ctl,
          maxLines: 8,
          style: TextStyle(fontSize: 12, color: nioPaint.text, fontFamily: 'monospace'),
          decoration: const InputDecoration(
            hintText: '粘贴抓包 JSON / cURL / URL / Token',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('解析')),
        ],
      ),
    );
    if (ok == true) await _applySmartText(ctl.text);
    ctl.dispose();
  }

  Future<void> _applySmartText(String text) async {
    if (text.trim().isEmpty) return;
    // 智能分类路由：备份整包 / 观星行程 / 车辆凭证互不串道（对齐 iOS 版分类器）
    final kind = SmartParse.classifySmartText(text);
    if (kind == NioSmartContentKind.backupBundle) {
      await _importBackupFromText(text);
      return;
    }
    if (kind == NioSmartContentKind.stargazingJSON) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('识别为观星行程 JSON（iOS 版专属功能），安卓版暂不支持观星看板'),
            backgroundColor: Color(0xFFE0A055),
          ),
        );
      }
      return;
    }
    final result = SmartParse.parse(text);
    final count = await creds.applySmartParse(result);
    // 刷新控制器
    _tokenCtl.text = creds.vehicleToken;
    _apiUrlCtl.text = creds.vehicleApiURL;
    _vehicleIdCtl.text = creds.vehicleId;
    _deviceIdCtl.text = creds.deviceId;
    _secretCtl.text = creds.vehicleSignSecret;
    _algoCtl.text = creds.vehicleSignAlgo;
    _changeUrlCtl.text = creds.changeURL;
    _changeTokenCtl.text = creds.changeToken;
    _checkinUrlCtl.text = creds.checkinURL;
    _checkinTokenCtl.text = creds.checkinToken;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0 ? '已回填 $count 个字段${result.notes.isNotEmpty ? "\n${result.notes.join("\n")}" : ""}' : '未识别到有效凭证字段',
            style: const TextStyle(color: Colors.white),
          ),
          backgroundColor: count > 0 ? const Color(0xFF2FB37C) : const Color(0xFFE05555),
          duration: const Duration(seconds: 3),
        ),
      );
      setState(() {});
    }
  }

  // MARK: - 备份与恢复

  Future<void> _exportBackup() async {
    final bundle = creds.exportBackup();
    const enc = JsonEncoder.withIndent('  ');
    final text = enc.convert(bundle);
    // 复制到剪贴板（最通用），同时尝试文件分享
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('备份 JSON 已复制到剪贴板', style: TextStyle(color: nioPaint.text)),
        backgroundColor: nioPaint.cardBackground,
      ),
    );
  }

  Future<void> _importBackup() async {
    var text = '';
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      text = data?.text ?? '';
    } catch (_) {}
    if (text.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('剪贴板为空，请先复制备份 JSON'),
            backgroundColor: Color(0xFFE05555)),
      );
      return;
    }
    await _importBackupFromText(text);
  }

  /// 统一备份导入：智能清洗 + 自动识别路由（兼容 iOS 导出的整包/合集 JSON）
  Future<void> _importBackupFromText(String rawText) async {
    final sanitized = SmartParse.sanitizeJsonText(rawText);
    final kind = SmartParse.classifySmartText(rawText);
    if (kind == NioSmartContentKind.stargazingJSON) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('识别为观星行程 JSON（iOS 版专属功能），安卓版暂不支持观星看板'),
            backgroundColor: Color(0xFFE0A055)),
      );
      return;
    }
    if (kind != NioSmartContentKind.backupBundle) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('不是有效的备份 JSON（需包含 backup_version 与 defaults 字段）'),
            backgroundColor: Color(0xFFE05555)),
      );
      return;
    }
    try {
      final bundle = jsonDecode(sanitized) as Map<String, dynamic>;
      final count = await creds.importBackup(bundle);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已恢复 $count 项配置'),
          backgroundColor: const Color(0xFF2FB37C),
        ),
      );
      // 重新加载控制器
      _tokenCtl.text = creds.vehicleToken;
      _apiUrlCtl.text = creds.vehicleApiURL;
      _vehicleIdCtl.text = creds.vehicleId;
      _deviceIdCtl.text = creds.deviceId;
      _secretCtl.text = creds.vehicleSignSecret;
      _algoCtl.text = creds.vehicleSignAlgo;
      setState(() {});
      service.startScheduling();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导入失败：$e'), backgroundColor: const Color(0xFFE05555)),
      );
    }
  }

  // MARK: - 连通性测试

  Future<void> _testConnection() async {
    await _saveAll();
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('正在拉取车况测试连通性…')));
    await service.fetchVehicle(force: true, announce: true);
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          service.vehicleData?.data?.status != null ? '连通成功，车况已更新 ✅' : '连通失败：${service.lastError ?? "无响应"}',
        ),
        backgroundColor: service.vehicleData?.data?.status != null
            ? const Color(0xFF2FB37C)
            : const Color(0xFFE05555),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    return Scaffold(
      backgroundColor: paint.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: paint.text,
        title: Text('蔚来看板 · 设置', style: TextStyle(color: paint.text, fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          _section(paint, '智能识别与一键填充', [
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: paint.accent),
                    onPressed: _smartFill,
                    icon: const Icon(Icons.paste, size: 16),
                    label: const Text('剪贴板智能填充'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _showInputDialog,
                    icon: const Icon(Icons.keyboard, size: 16),
                    label: const Text('手动粘贴'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '支持：抓包 JSON（vehicle_token / vehicle_id / device_id / sign_secret…）、'
              '完整抓包 URL、cURL 命令、纯 Bearer Token。'
              '安卓端可用 Reqable / HttpCanary 抓取蔚来 App 请求后复制粘贴。',
              style: TextStyle(fontSize: 11, color: paint.textSoft, height: 1.5),
            ),
          ]),
          _pushServerSection(paint),
          _section(paint, '车辆凭证', [
            _field('Access Token（车级 / 用户级）', _tokenCtl, obscure: true),
            _field('抓包 URL（支持多行多条 RVS 链接）', _apiUrlCtl, maxLines: 3),
            _field('Vehicle ID', _vehicleIdCtl),
            _field('Device ID', _deviceIdCtl),
          ]),
          _section(paint, '动态签名（免抓包长期模式）', [
            _field('签名密钥 sign_secret', _secretCtl, obscure: true),
            _field('签名算法（md5_full / md5_append…）', _algoCtl),
            Text(
              '填入 Vehicle ID + Device ID + sign_secret 后，每次请求动态计算 MD5 时间戳签名，'
              '永不过期。app_id=10001 与 Android 客户端身份一致。',
              style: TextStyle(fontSize: 11, color: paint.textSoft, height: 1.5),
            ),
          ]),
          _section(paint, '扩展服务', [
            _field('换电/订单接口 URL', _changeUrlCtl, maxLines: 2),
            _field('订单 Token', _changeTokenCtl, obscure: true),
            _field('签到接口 URL', _checkinUrlCtl, maxLines: 2),
            _field('签到 Token', _checkinTokenCtl, obscure: true),
          ]),
          _section(paint, '调度与测试', [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: paint.accent,
              title: Text('自动轮询车况', style: TextStyle(fontSize: 14, color: paint.text)),
              subtitle: Text('行驶/充电中自动加速到约 1 分钟', style: TextStyle(fontSize: 11, color: paint.textSoft)),
              value: creds.autoPollEnabled,
              onChanged: (v) {
                setState(() {
                  creds.autoPollEnabled = v;
                });
                creds.saveExtra('nio_is_auto_poll_enabled', v);
                if (v) service.startScheduling();
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('轮询间隔', style: TextStyle(fontSize: 14, color: paint.text)),
              subtitle: Text('${creds.pollIntervalSeconds} 秒（最低 60s）', style: TextStyle(fontSize: 11, color: paint.textSoft)),
              trailing: SizedBox(
                width: 160,
                child: Slider(
                  value: creds.pollIntervalSeconds.toDouble().clamp(60, 600),
                  min: 60, max: 600, divisions: 54,
                  activeColor: paint.accent,
                  onChanged: (v) {
                    setState(() => creds.pollIntervalSeconds = v.round());
                    creds.saveExtra('nio_vehicle_poll_interval_seconds', v.round());
                  },
                ),
              ),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: paint.accent),
              onPressed: _testConnection,
              icon: const Icon(Icons.network_check, size: 16),
              label: const Text('保存并测试连通性'),
            ),
          ]),
          _section(paint, '主题外观', [
            _themeEntry(paint),
          ]),
          _section(paint, '备份与恢复', [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exportBackup,
                    icon: const Icon(Icons.upload_outlined, size: 16),
                    label: const Text('导出备份'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _importBackup,
                    icon: const Icon(Icons.download_outlined, size: 16),
                    label: const Text('导入恢复'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '导出后 JSON 复制到剪贴板；换机时把备份 JSON 复制到剪贴板再点导入恢复，'
              '凭证与偏好一条龙迁移。',
              style: TextStyle(fontSize: 11, color: paint.textSoft, height: 1.5),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _pushServerSection(NIOThemePaint paint) {
    final push = CredentialPushServer.shared;
    return AnimatedBuilder(
      animation: push,
      builder: (context, _) {
        return _section(paint, '局域网凭证直推', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeColor: paint.accent,
            title: Text('监听 8997 端口接收推送', style: TextStyle(fontSize: 14, color: paint.text)),
            subtitle: Text(
              push.statusMessage + (push.receiveCount > 0 ? ' · 累计接收 ${push.receiveCount} 次' : ''),
              style: TextStyle(fontSize: 11, color: paint.textSoft),
            ),
            value: push.isListening,
            onChanged: (v) => push.setEnabled(v),
          ),
          if (push.isListening)
            FutureBuilder<List<String>>(
              future: CredentialPushServer.lanAddresses(),
              builder: (context, snap) {
                final addrs = snap.data ?? const [];
                if (addrs.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('未检测到局域网地址（当前可能无 Wi-Fi 连接）',
                        style: TextStyle(fontSize: 11, color: paint.textSoft)),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final addr in addrs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(addr,
                                  style: TextStyle(fontSize: 12, color: paint.text, fontFamily: 'monospace')),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.copy, size: 15, color: paint.textSoft),
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: addr));
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('已复制 $addr',
                                        style: TextStyle(color: nioPaint.text)),
                                        backgroundColor: nioPaint.cardBackground),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          Text(
            '与 iOS 版直推协议完全兼容：抓包脚本（Shadowrocket / mitmproxy / Reqable 规则）'
            '把凭证 POST 到上面的地址，本 App 自动识别回填并刷新车况。'
            '推送时请保持本 App 在前台或最近任务中（安卓后台会挂起端口监听）。',
            style: TextStyle(fontSize: 11, color: paint.textSoft, height: 1.5),
          ),
        ]);
      },
    );
  }

  Widget _themeEntry(NIOThemePaint paint) {
    final style = AnimeThemeService.shared.currentStyle;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          gradient: nioPaint.accentGradient,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(style.themeIcon, color: Colors.white, size: 18),
      ),
      title: Text(style.displayName, style: TextStyle(fontSize: 14, color: paint.text)),
      subtitle: Text(style.description, style: TextStyle(fontSize: 11, color: paint.textSoft)),
      trailing: Icon(Icons.chevron_right, color: paint.textSoft),
      onTap: () async {
        await showModalBottomSheet<void>(
          context: context,
          backgroundColor: paint.cardBackground,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => const ThemePickerSheet(),
        );
        setState(() {});
      },
    );
  }

  Widget _section(NIOThemePaint paint, String title, List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: paint.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: paint.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: paint.text),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController ctl, {bool obscure = false, int maxLines = 1}) {
    final paint = nioPaint;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: paint.textSoft)),
          const SizedBox(height: 4),
          TextField(
            controller: ctl,
            obscureText: obscure,
            maxLines: maxLines,
            style: TextStyle(fontSize: 13, color: paint.text, fontFamily: 'monospace'),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: paint.well,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: paint.stroke),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: paint.stroke),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: paint.accent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
