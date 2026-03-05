import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../HttpClient/http_client.dart';
import 'package:fast_gbk/fast_gbk.dart';
import '../SharedPerfs/user_info.dart';

class NetworkPage extends StatefulWidget {
  const NetworkPage({super.key});

  @override
  State<NetworkPage> createState() => _NetworkPageState();
}

class _NetworkPageState extends State<NetworkPage> {
  List<Device>? devices;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _getDevices();
  }

  Future<void> _getDevices() async {
    final dio = Client.instance.dio;
    try {
      // 为了过风控的两次请求,不然会提示登录过期
      await dio.get('http://10.245.1.113:8080/selfservice/');
      await dio.get(
        'http://10.245.1.113:8080/selfservice/module/webcontent/web/loginjudge_self.jsf',
      );

      final res = await dio.get(
        'http://10.245.1.113:8080/selfservice/module/webcontent/web/onlinedevice_list.jsf',
        options: Options(responseType: ResponseType.bytes),
      );

      final bytes = res.data as List<int>;
      final html = gbk.decode(bytes);

      if (mounted) {
        setState(() {
          devices = Device.parseListFromHtml(html);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('获取设备列表失败: $e')));
      }
    }
  }

  /// 下线请求
  Future<bool> shutup(String ip) async {
    try {
      final dio = Client.instance.dio;
      final user = await User.getInstance();
      final res = await dio.post(
        'http://10.245.1.113:8080/selfservice/module/userself/web/userself_ajax.jsf?methodName=indexBean.kickUserBySelfForAjax',
        data: {'key': '${user.uid}:$ip'},
      );
      var data = res.data.toString();
      data = data.trim();
      return data.startsWith('true');
    } catch (e) {
      return false;
    }
  }

  /// 处理下线点击事件
  Future<void> _handleKickDevice(Device device) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('断开连接'),
          content: Text('确定要将设备 "${device.nickname}" 下线吗？\n该设备将立即断开校园网连接。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text('下线'),
            ),
          ],
        );
      },
    );

    if (confirm != true || !mounted) return;

    // 显示加载中提示
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('正在发送下线指令...'),
        duration: Duration(seconds: 1),
      ),
    );

    final success = await shutup(device.ip!);

    if (!mounted) return;

    if (success) {
      setState(() {
        devices?.remove(device);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('设备已下线')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('下线失败，请稍后重试'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('校园网管理'),
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () {
            Scaffold.of(context).openDrawer();
          },
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _getDevices,
              child: devices == null || devices!.isEmpty
                  ? _buildEmptyState(context)
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: devices!.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        return _buildDeviceCard(context, devices![index]);
                      },
                    ),
            ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return ListView(
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.3),
        Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.wifi_off,
                size: 64,
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              const SizedBox(height: 16),
              const Text("当前没有在线设备"),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDeviceCard(BuildContext context, Device device) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainer, // 使用 MD3 推荐的容器背景色
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. 顶部：图标 + 设备名 + 系统
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _getSystemIcon(device.system),
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        device.nickname ?? "未知设备",
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        device.system ?? "未知系统",
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.outline,
                        ),
                      ),
                    ],
                  ),
                ),
                // 在线状态标签
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.green.withValues(alpha: 0.5),
                    ),
                  ),
                  child: const Text(
                    "在线",
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 16),

            // 2. 信息网格
            _InfoRow(icon: Icons.link, label: "IP地址", value: device.ip),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.fingerprint,
              label: "MAC地址",
              value: device.mac,
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.access_time,
              label: "上线时间",
              value: device.startTime,
            ),

            const SizedBox(height: 16),

            // 3. 底部操作按钮
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () => _handleKickDevice(device),
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.errorContainer,
                  foregroundColor: colorScheme.onErrorContainer,
                  elevation: 0,
                ),
                icon: const Icon(Icons.wifi_off, size: 18),
                label: const Text("下线"),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getSystemIcon(String? system) {
    if (system == null) return Icons.device_unknown;
    final s = system.toLowerCase();
    if (s.contains('win')) return Icons.window;
    if (s.contains('android')) return Icons.android;
    if (s.contains('iphone') || s.contains('ipad') || s.contains('mac')) {
      return Icons.apple;
    }
    if (s.contains('linux')) return Icons.terminal;
    return Icons.smartphone; // 默认图标
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Icon(icon, size: 16, color: colorScheme.outline),
        const SizedBox(width: 8),
        Text(
          "$label: ",
          style: textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        Expanded(
          child: Text(
            value ?? "-",
            style: textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
              fontFamily: 'monospace', // 这里的字体让 IP/MAC 显示更整齐
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class Device {
  String? nickname;
  String? ip;
  String? mac;
  String? system;
  String? startTime;

  Device({this.nickname, this.ip, this.mac, this.system, this.startTime});

  static List<Device> parseListFromHtml(String html) {
    List<Device> deviceList = [];

    // 定义正则
    RegExp reg = RegExp(
      r'<input id="inputId\w+?" type="hidden" value="(.*?)">.*?<input id="userIp\w+?" type="hidden" value="(.*?)">.*?<input id="usermac\w+?" type="hidden" value="(.*?)">.*?<input id="systemtype\w+?" type="hidden" value="(.*?)">.*?<input id="createTimeStr\w+?" type="hidden" value="(.*?)">',
      dotAll: true,
      caseSensitive: false,
    );

    // 查找所有匹配项
    Iterable<RegExpMatch> matches = reg.allMatches(html);

    // 遍历匹配结果
    for (var match in matches) {
      // 创建 Device 对象并添加到列表
      deviceList.add(
        Device(
          nickname: match.group(1),
          ip: match.group(2),
          mac: match.group(3),
          system: match.group(4),
          startTime: match.group(5),
        ),
      );
    }

    return deviceList;
  }

  @override
  String toString() {
    return 'Device(Name: $nickname, IP: $ip, Mac: $mac)\n';
  }
}
