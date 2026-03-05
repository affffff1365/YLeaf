// lib/more_services.dart
import 'dart:io'; // 1. 引入 IO 库用于检测平台
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../HttpClient/http_client.dart';
import '../SharedPerfs/user_info.dart';

class MoreServicesPage extends StatelessWidget {
  const MoreServicesPage({super.key});

  // 配置服务列表
  final List<Map<String, String>> services = const [
    {
      'title': '违纪处分',
      'icon': 'warning_amber',
      'url':
          'https://xg.yzu.edu.cn/xsfw/sys/swmydwjcfapp/*default/index.do#/wdwjcf',
    },
    {
      'title': '奖学金',
      'icon': 'emoji_events',
      'url':
          'https://xg.yzu.edu.cn/xsfw/sys/swmjxjapp/*default/index.do#/scholarshiplist/scholarshiplist',
    },
    {
      'title': '学生请假',
      'icon': 'flight_takeoff',
      'url':
          'https://xg.yzu.edu.cn/xsfw/sys/swmxsqjapp/*default/index.do#/qjsq',
    },
    {
      'title': '学生基本信息',
      'icon': 'account_box',
      'url':
          'https://xg.yzu.edu.cn/xsfw/sys/swmjbxxapp/*default/index.do#/wdxx',
    },
    {
      'title': '学生医保',
      'icon': 'medical_services',
      'url': 'https://xg.yzu.edu.cn/xsfw/sys/swmxsybappyzu/*default/index.do#/',
    },
    {
      'title': '困难认定',
      'icon': 'volunteer_activism',
      'url':
          'https://xg.yzu.edu.cn/xsfw/sys/swmknsapp/*default/index.do#/ydwdknrd',
    },
    {
      'title': '困难申请',
      'icon': 'request_quote',
      'url':
          'https://xg.yzu.edu.cn/xsfw/sys/swmknbzapp/*default/index.do#/index/supplylist',
    },
    {
      'title': '素质测评(桌面端)',
      'icon': 'monitor',
      'url':
          'https://xg.yzu.edu.cn/xsfw/sys/zhcptybbapp/*default/index.do#/zcdf',
    },
    {'title': '批改网', 'icon': '', 'url': 'https://www.pigai.org/'},
    {
      'title': '校外VPN',
      'icon': 'vpn_key',
      'url': 'https://webvpn.yzu.edu.cn/login?cas_login=true',
    },
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: const Text('更多服务'),
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () {
            Scaffold.of(context).openDrawer();
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 提示信息卡片
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: colorScheme.secondaryContainer.withOpacity(0.4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 20,
                  color: colorScheme.secondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '此页面为 webview 兼容模式,未来可能会做普通页面.桌面端暂不支持',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 服务列表卡片
          Card(
            elevation: 0,
            color: colorScheme.surfaceContainer,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: services.length,
              separatorBuilder: (context, index) => Divider(
                height: 1,
                thickness: 0.5,
                indent: 56,
                endIndent: 16,
                color: colorScheme.outlineVariant.withOpacity(0.5),
              ),
              itemBuilder: (context, index) {
                final item = services[index];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _getIcon(item['icon']),
                      color: colorScheme.onPrimaryContainer,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    item['title']!,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  // 如果是 Windows，显示一个禁用的图标或者不同的颜色提示（可选，这里保持样式一致）
                  trailing: Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: colorScheme.outlineVariant,
                  ),
                  onTap: () {
                    // 2. 核心修改：检测平台
                    if (Platform.isWindows ||
                        Platform.isLinux ||
                        Platform.isMacOS) {
                      _showNotSupportedSnackBar(context);
                      return;
                    }

                    // 移动端才进行跳转
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => ServiceWebViewPage(
                          title: item['title']!,
                          url: item['url']!,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // 显示不支持的提示
  void _showNotSupportedSnackBar(BuildContext context) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('桌面端暂不支持 WebView 功能，请使用手机访问')));
  }

  IconData _getIcon(String? name) {
    switch (name) {
      case 'warning_amber':
        return Icons.warning_amber;
      case 'emoji_events':
        return Icons.emoji_events;
      case 'flight_takeoff':
        return Icons.flight_takeoff;
      case 'account_box':
        return Icons.account_box;
      case 'medical_services':
        return Icons.medical_services;
      case 'volunteer_activism':
        return Icons.volunteer_activism;
      case 'request_quote':
        return Icons.request_quote;
      case 'monitor':
        return Icons.monitor;
      case 'vpn_key':
        return Icons.vpn_key;
      default:
        return Icons.web;
    }
  }
}

class ServiceWebViewPage extends StatefulWidget {
  final String title;
  final String url;

  const ServiceWebViewPage({super.key, required this.title, required this.url});

  @override
  State<ServiceWebViewPage> createState() => _ServiceWebViewPageState();
}

class _ServiceWebViewPageState extends State<ServiceWebViewPage> {
  late final WebViewController _controller;
  bool _isLoading = true;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    // 这里也可以加一层保险，虽然入口已经拦截了
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) return;
    _initWebView();
  }

  void _initWebView() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (String url) async {
            if (mounted) setState(() => _isLoading = false);
            await _controller.runJavaScript(_getInjectedScript());
          },
          onProgress: (int progress) {
            if (mounted) setState(() => _progress = progress / 100);
          },
        ),
      );

    _startLoadSequence();
  }

  Future<void> _startLoadSequence() async {
    await _syncCookies();
    if (mounted) {
      _controller.setBackgroundColor(Theme.of(context).scaffoldBackgroundColor);
      _controller.loadRequest(Uri.parse(widget.url));
    }
  }

  String _getInjectedScript() {
    final user = User.instance;
    final username = user?.uid ?? '';
    final password = user?.password ?? '';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return '''
      (function() {
        var isDark = $isDark;
        if (isDark) {
            if (!document.getElementById('yzu-dark-mode-style')) {
                var style = document.createElement('style');
                style.id = 'yzu-dark-mode-style';
                style.innerHTML = `
                    html { filter: invert(1) hue-rotate(180deg) !important; background-color: #000 !important; }
                    img, video, iframe, canvas, svg { filter: invert(1) hue-rotate(180deg) !important; }
                    div[style*="background-image"] { filter: invert(1) hue-rotate(180deg) !important; }
                `;
                document.head.appendChild(style);
            }
        }
        var username = "$username";
        var password = "$password";
        if (username && password) {
            function fillAndLogin() {
              var uInputs = document.querySelectorAll("input[placeholder='请输入学工号'], input[name='username']");
              uInputs.forEach(input => {
                 if(input.value !== username) {
                    input.value = username;
                    input.dispatchEvent(new Event('input', { bubbles: true }));
                 }
              });
              var pInputs = document.querySelectorAll("input[placeholder='首次登录前请先进行账号激活'], input[type='password']");
              pInputs.forEach(input => {
                 if(input.value !== password) {
                    input.value = password;
                    input.dispatchEvent(new Event('input', { bubbles: true }));
                 }
              });
              if (uInputs.length > 0 && pInputs.length > 0) {
                  var loginButtons = [
                      ...document.querySelectorAll('button[type="submit"]'),
                      ...document.querySelectorAll('button[id="submitBtn"]'),
                      ...document.querySelectorAll('.auth_login_btn') 
                  ];
                  var btn = loginButtons.find(b => b.offsetWidth > 0 && b.offsetHeight > 0);
                  if (btn) setTimeout(() => btn.click(), 500);
              }
            }
            fillAndLogin();
            if (!window.hasInjectedAutoLogin) {
                window.hasInjectedAutoLogin = true;
                setInterval(fillAndLogin, 1000);
            }
        }
      })();
    ''';
  }

  Future<void> _syncCookies() async {
    try {
      final uri = Uri.parse(widget.url);
      final cookieJar = Client.instance.cookieJar;
      final cookies = await cookieJar.loadForRequest(uri);
      final cookieManager = WebViewCookieManager();
      for (var c in cookies) {
        await cookieManager.setCookie(
          WebViewCookie(
            name: c.name,
            value: c.value,
            domain: c.domain ?? uri.host,
            path: c.path ?? '/',
          ),
        );
      }
    } catch (e) {
      debugPrint("Cookie error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    // 3. 再次防止 WebView 在 Windows 渲染导致崩溃
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: const Center(child: Text("当前平台不支持 WebView")),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        bottom: _isLoading
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(
                  value: _progress,
                  color: Theme.of(context).colorScheme.primary,
                ),
              )
            : null,
      ),
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF121212)
          : Colors.white,
      body: WebViewWidget(controller: _controller),
    );
  }
}
