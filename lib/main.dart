import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'SharedPerfs/user_info.dart';
import 'Pages/holiday.dart';
import 'Pages/schedule.dart';
import 'Pages/login.dart';
import 'Pages/network.dart';
import 'Pages/evaluation.dart';
import 'Pages/select_courses.dart';
import 'Pages/search_score.dart';
import 'HttpClient/http_client.dart';
import 'Pages/webview.dart';
import 'Pages/test.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 1. 等待用户数据加载
  await User.getInstance();

  // 2. 核心修改：在启动前检查登录状态
  final user = User.instance;
  final bool isLogin = user != null && user.isLogin;

  // 3. 决定初始路由：已登录去主页(/)，未登录去登录页(/Login)
  final String initialRoute = isLogin ? '/' : '/Login';

  runApp(MyApp(initialRoute: initialRoute));
}

class MyApp extends StatelessWidget {
  final String initialRoute; // 接收初始路由

  const MyApp({super.key, required this.initialRoute});

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightColorScheme, darkColorScheme) {
        return MaterialApp(
          title: 'YLeaf',
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: lightColorScheme,
            appBarTheme: const AppBarTheme(scrolledUnderElevation: 0),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            colorScheme: darkColorScheme,
            appBarTheme: const AppBarTheme(scrolledUnderElevation: 0),
          ),
          builder: (context, child) {
            // 强制设置文字缩放比例为 1.0，不随系统改变
            return MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.noScaling),
              child: child!,
            );
          },
          // 路由生成逻辑
          onGenerateRoute: (settings) {
            // 路由守卫方法
            Widget checkLogin(Widget target) {
              final user = User.instance;
              if (user != null && user.isLogin) {
                return target;
              }
              // 如果中途登录失效，跳转登录，并告知登录后返回原本想去的页面
              return LoginPage(nextRoute: settings.name);
            }

            switch (settings.name) {
              case '/Schedule':
                return MaterialPageRoute(
                  builder: (_) => checkLogin(const SchedulePage()),
                );
              case '/Holiday':
                return MaterialPageRoute(
                  builder: (_) => checkLogin(const HolidayPage()),
                );
              case "/Network":
                return MaterialPageRoute(
                  builder: (_) => checkLogin(const NetworkPage()),
                );
              case "/Evaluation":
                return MaterialPageRoute(
                  builder: (_) => checkLogin(const EvaluationPage()),
                );
              case "/SelectCourses":
                return MaterialPageRoute(
                  builder: (_) => checkLogin(const SelectCoursesPage()),
                );
              case "/Score":
                return MaterialPageRoute(
                  builder: (_) => checkLogin(const SearchScorePage()),
                );

              case '/Login':
                // 登录页不需要守卫
                return MaterialPageRoute(builder: (_) => const LoginPage());

              default:
                // 默认路由（即 '/'），也加上守卫，双重保险
                return MaterialPageRoute(
                  builder: (_) => checkLogin(const Home()),
                );
            }
          },
          // 4. 使用 main 函数传入的初始路由
          initialRoute: initialRoute,
          debugShowCheckedModeBanner: false,
        );
      },
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _selectedIndex = 1;
  UserProfile? _userProfile;
  bool _isLoadingUser = true;
  final List<Widget> _pages = [
    const SchedulePage(),
    const HolidayPage(),
    const NetworkPage(),
    const EvaluationPage(),
    const SelectCoursesPage(),
    const SearchScorePage(),
    const MoreServicesPage(),
    TestPage(),
  ];

  // 处理侧边栏切换
  void _handleNavigationChange(int index) {
    setState(() {
      _selectedIndex = index;
    });
    Navigator.pop(context);
  }

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    try {
      final dio = Client.instance.dio;
      //登录
      var res = await dio.get('https://self.yzu.edu.cn/');
      // 1. 获取 objectId
      res = await dio.get('https://self.yzu.edu.cn/getUser');
      final objectId = (res.data as Map)['objectId'] as String;

      // 2. 获取 personId
      res = await dio.get(
        'https://self.yzu.edu.cn/linkid/api/user/getPersonId/$objectId',
      );
      final userId = res.data['data'] as String;

      // 3. 获取详细信息
      res = await dio.post(
        'https://self.yzu.edu.cn/linkid/api/aggregate/user/userInfo/$userId',
        data: '{}',
      );

      final data = res.data['data'];
      if (mounted) {
        setState(() {
          _userProfile = UserProfile.fromJson(data);
          _isLoadingUser = false;
        });
      }
    } on Exception catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingUser = false;
          print('用户信息加载失败$e');
        });
      }
    }
  }

  // 显示用户信息对话框
  void _showUserInfoDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.account_circle, size: 28),
              const SizedBox(width: 12),
              const Text("个人信息"),
            ],
          ),
          content: _isLoadingUser
              ? const SizedBox(
                  height: 100,
                  child: Center(child: CircularProgressIndicator()),
                )
              : _userProfile == null
              ? const Text("加载失败")
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _infoRow("姓名", _userProfile!.name),
                    _infoRow("学号/工号", User.instance?.uid ?? "未知"), // 从本地存储取 ID
                    const Divider(),
                    _infoRow("入学年份", "${_userProfile!.enrollmentYear}"),
                    _infoRow("身份证", _userProfile!.idCard),
                    _infoRow("手机号", _userProfile!.phone),
                    _infoRow("邮箱", _userProfile!.email),
                  ],
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("关闭"),
            ),
          ],
        );
      },
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 70,
            child: Text(
              "$label:",
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      drawer: NavigationDrawer(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _handleNavigationChange,
        children: [
          // 侧边栏头部
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 16, 16, 10),
            child: InkWell(
              onTap: _showUserInfoDialog, // 点击触发对话框
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: colorScheme.primaryContainer,
                      child: Text(
                        _userProfile?.name.isNotEmpty == true
                            ? _userProfile!.name.substring(0, 1)
                            : "",
                        style: TextStyle(
                          color: colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _userProfile?.name ?? "加载中...",
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            User.instance?.uid ?? "",
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const Divider(indent: 28, endIndent: 28),

          const NavigationDrawerDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule),
            label: Text('实时课表'),
          ),
          const NavigationDrawerDestination(
            icon: Icon(Icons.holiday_village_outlined),
            selectedIcon: Icon(Icons.holiday_village),
            label: Text('假期登记'),
          ),
          const NavigationDrawerDestination(
            icon: Icon(Icons.network_check_outlined),
            selectedIcon: Icon(Icons.network_check),
            label: Text('校园网络'),
          ),
          const NavigationDrawerDestination(
            icon: Icon(Icons.star_half_outlined),
            selectedIcon: Icon(Icons.star_half),
            label: Text('教学评价'),
          ),
          const NavigationDrawerDestination(
            icon: Icon(Icons.school_outlined),
            selectedIcon: Icon(Icons.school),
            label: Text('在线选课'),
          ),
          const NavigationDrawerDestination(
            icon: Icon(Icons.analytics_outlined),
            selectedIcon: Icon(Icons.analytics),
            label: Text('成绩查询'),
          ),
          const NavigationDrawerDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view),
            label: Text('更多服务'),
          ),
          if (kDebugMode)
            const NavigationDrawerDestination(
              icon: Icon(Icons.privacy_tip_outlined),
              selectedIcon: Icon(Icons.privacy_tip),
              label: Text('Test'),
            ),
          const Divider(indent: 28, endIndent: 28),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextButton.icon(
              onPressed: () async {
                Navigator.of(context).pushNamed('/Login');
              },
              icon: const Icon(Icons.logout),
              label: const Text('重新登录'),
              style: TextButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              ),
            ),
          ),
        ],
      ),
      body: _pages[_selectedIndex],
    );
  }
}
//-------------------modal-------------------------

class UserProfile {
  final String name; // XM
  final String idCard; // IDCARD (已脱敏)
  final String phone; // TEL (已脱敏)
  final String email; // MBEMAIL
  final int enrollmentYear; // RXNY

  UserProfile({
    required this.name,
    required this.idCard,
    required this.phone,
    required this.email,
    required this.enrollmentYear,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      name: json['XM'] ?? '未知用户',
      idCard: json['IDCARD'] ?? '',
      phone: json['TEL'] ?? '',
      email: json['MBEMAIL'] ?? '',
      enrollmentYear: json['RXNY'] ?? 0,
    );
  }
}
