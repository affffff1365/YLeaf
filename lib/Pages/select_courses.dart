import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:yleaf/HttpClient/http_client.dart';
import 'package:html_unescape/html_unescape.dart';
import 'course_selection_failed.dart';

// 定义选课模式枚举
enum SelectMode {
  plan, // 方案选课
  public, // 公选课/校系选课
}

class SelectCoursesPage extends StatefulWidget {
  const SelectCoursesPage({super.key});

  @override
  State<SelectCoursesPage> createState() => _SelectCoursesPageState();
}

class _SelectCoursesPageState extends State<SelectCoursesPage> {
  // 核心参数
  static String? _fajhhNum; // 方案计划号 (如 8842)
  static String? _jhxnNum; // 计划学年 (如 2024-2025-1-1)
  static String? _fajhh; // 方案名字
  static String? _jhxn; // 计划学年名字

  // 状态管理
  static SelectMode _currentMode = SelectMode.plan; // 默认方案选课
  final TextEditingController _searchController = TextEditingController();

  List<Course> _searchResults = [];
  bool _isSearching = false;
  bool _isInitLoading = true;
  String? _notSelection;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _initPageData();
  }

  Future<void> _initPageData() async {
    final dio = Client.instance.dio;
    try {
      // 1. 登录
      await dio.get('http://ydjwxs.yzu.edu.cn/sigin');

      // 2. 访问选课首页获取 Token 和 计划号
      final res = await dio.get(
        'http://ydjwxs.yzu.edu.cn/student/courseSelect/courseSelect/index',
      );
      final html = res.data.toString();
      final notSelectionMatch = RegExp(
        r'<i class="ace-icon fa fa-exclamation-triangle red"></i>(.*?)</div>',
        dotAll: true,
      ).firstMatch(html);
      _notSelection = notSelectionMatch?.group(1);
      final fajhhMatch = RegExp(r'''\?fajhh=(\d*?)'\)''').firstMatch(html);
      final jhxnMatch = RegExp(r'(\d{4}-\d{4})学年(.)').firstMatch(html);
      final fajhhmzMatch = RegExp(
        r'学年.*?<font color="blue">(.*?)<',
        dotAll: true,
      ).firstMatch(html);

      if (fajhhMatch != null && jhxnMatch != null && fajhhmzMatch != null) {
        if (mounted) {
          setState(() {
            _fajhh = fajhhmzMatch.group(1);
            _jhxn = jhxnMatch.group(0);
            _jhxnNum =
                jhxnMatch.group(1)! + transformSeason(jhxnMatch.group(2)!);
            _fajhhNum = fajhhMatch.group(1)!;
            _isInitLoading = false;
          });
        }
      } else {
        throw Exception("无法获取选课方案信息，请稍后重试");
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitLoading = false;
          _errorMsg = e.toString();
        });
      }
    }
  }

  String transformSeason(String season) {
    return season == '春' ? '-2-1' : '-1-1';
  }

  // 切换模式
  void _switchMode(SelectMode mode) {
    if (_currentMode == mode) return;
    setState(() {
      _currentMode = mode;
      _searchResults = []; // 清空列表
      _searchController.clear(); // 清空搜索框
    });
  }

  Future<void> _doSearch() async {
    if (_fajhhNum == null || _jhxnNum == null) return;

    FocusManager.instance.primaryFocus?.unfocus();

    setState(() {
      _isSearching = true;
      _searchResults = []; // 先清空，防止数据混淆
    });

    final dio = Client.instance.dio;
    final keyword = _searchController.text.trim();

    try {
      final isNum = RegExp(r'^\d+$').hasMatch(keyword);

      // 基础参数
      final Map<String, dynamic> params = {
        "fajhh": _fajhhNum,
        "jhxn": _jhxnNum,
        "kcsxdm": "",
        "kch": isNum ? keyword : "",
        "kcm": isNum ? "" : keyword,
        "searchtj": keyword,
        "kxh": "",
        "kclbdm": "",
        "kzh": "",
        "xqh": "",
        "xq": "0",
        "jc": "0",
      };

      String apiUrl;
      if (_currentMode == SelectMode.plan) {
        // 方案选课接口
        apiUrl =
            'http://ydjwxs.yzu.edu.cn/student/courseSelect/planCourse/courseList';
      } else {
        // 公选课/校系选课接口
        apiUrl =
            'http://ydjwxs.yzu.edu.cn/student/courseSelect/schoolCourse/courseList';
      }

      final res = await dio.post(
        apiUrl,
        data: params,
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );

      final data = res.data;
      List<Course> parsedList = [];

      if (data is Map) {
        // 根据模式解析不同的字段
        if (_currentMode == SelectMode.plan && data['rwfalist'] != null) {
          final List list = data['rwfalist'];
          parsedList = list.map((e) => Course.fromJson(e)).toList();
        } else if (_currentMode == SelectMode.public &&
            data['rwXarxkZlList'] != null) {
          final List list = data['rwXarxkZlList'];
          parsedList = list.map((e) => Course.fromJson(e)).toList();
        }
      }

      if (mounted) {
        setState(() {
          _searchResults = parsedList;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("加载失败: $e")));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSearching = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_currentMode == SelectMode.plan ? "方案内选课" : "校系公选课"),
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () {
            Scaffold.of(context).openDrawer();
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.report_problem_outlined),

            tooltip: "选课失败记录",
            onPressed: _notSelection == null
                ? () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const CourseSelectionFailedPage(),
                      ),
                    );
                  }
                : null,
          ),
          // 模式切换菜单
          PopupMenuButton<SelectMode>(
            enabled: _notSelection == null,
            icon: const Icon(Icons.swap_horiz_outlined),
            initialValue: _currentMode,
            onSelected: _switchMode,
            itemBuilder: (BuildContext context) => <PopupMenuEntry<SelectMode>>[
              const PopupMenuItem<SelectMode>(
                value: SelectMode.plan,
                child: Row(
                  children: [
                    Icon(Icons.assignment_outlined, size: 20),
                    SizedBox(width: 12),
                    Text('方案内课程'),
                  ],
                ),
              ),
              const PopupMenuItem<SelectMode>(
                value: SelectMode.public,
                child: Row(
                  children: [
                    Icon(Icons.public, size: 20),
                    SizedBox(width: 12),
                    Text('公选/校系课'),
                  ],
                ),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SearchBar(
              controller: _searchController,
              enabled: _notSelection == null,
              hintText: _currentMode == SelectMode.plan
                  ? '搜索课程名,课程号 留空即全部'
                  : '搜索课程名,课程号 留空即随机',
              elevation: WidgetStateProperty.all(0.0),
              leading: Icon(Icons.search),
              trailing: [
                if (_isSearching)
                  const Padding(
                    padding: EdgeInsets.only(right: 8.0),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: _doSearch,
                  ),
              ],
              onSubmitted: (_) => _doSearch(),
            ),
          ),
        ),
      ),
      body: _buildBody(colorScheme),
    );
  }

  Widget _buildBody(ColorScheme colorScheme) {
    if (_isInitLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_notSelection != null) {
      var unescape = HtmlUnescape();
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FractionallySizedBox(
              widthFactor: 0.8,
              child: Text(
                unescape.convert(_notSelection.toString().trim()),
                textAlign: TextAlign.center,
              ),
            ),
            TextButton(onPressed: _initPageData, child: const Text("重试")),
          ],
        ),
      );
    }

    if (_errorMsg != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.grey),
            const SizedBox(height: 8),
            Text(_errorMsg!),
            TextButton(onPressed: _initPageData, child: const Text("重试")),
          ],
        ),
      );
    }

    if (_searchResults.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('¯\_(ツ)_/¯', style: const TextStyle(color: Colors.grey)),
            if (_fajhhNum != null)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Text(
                  "$_jhxn\n$_fajhh",
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _searchResults.length,
      cacheExtent: 500,
      itemBuilder: (context, index) {
        return RepaintBoundary(
          child: _CourseSelectionCard(
            key: ValueKey(
              "${_searchResults[index].courseCode}_${_searchResults[index].classCode}",
            ),
            course: _searchResults[index],
            fajhh: _fajhhNum!,
            jhxn: _jhxnNum!,
          ),
        );
      },
    );
  }
}

/// 3. 单个课程卡片 (优化版：移除内部 API 请求)
class _CourseSelectionCard extends StatefulWidget {
  final Course course;
  final String fajhh;
  final String jhxn;

  const _CourseSelectionCard({
    super.key, // 加上 key
    required this.course,
    required this.fajhh,
    required this.jhxn,
  });

  @override
  State<_CourseSelectionCard> createState() => _CourseSelectionCardState();
}

class _CourseSelectionCardState extends State<_CourseSelectionCard> {
  bool _isExpanded = false;

  // 提交选课
  Future<void> _submitSelect() async {
    _showLoading(context);
    final dio = Client.instance.dio;
    try {
      // 1. 获取选课 Token
      final tokenRes = await dio.get(
        'http://ydjwxs.yzu.edu.cn/student/courseSelect/courseSelect/index',
      );
      final tokenMatch = RegExp(
        r'id="tokenValue"\s+value="(\w+)"',
      ).firstMatch(tokenRes.data.toString());
      final token = tokenMatch?.group(1);

      if (token == null) throw Exception("获取选课令牌失败");

      // 2. 构造数据
      final kcIds =
          "${widget.course.courseCode}_${widget.course.classCode}_${widget.jhxn}";

      final formData = {
        "dealType": "2",
        "fajhh": widget.fajhh,
        "kcIds": kcIds,
        "kcms": "",
        "sj": "0_0",
        "kclbdm": "",
        "kzh": "",
        "xqh": "",
        "inputCode": "undefined",
        "tokenValue": token,
      };

      final res = await dio.post(
        'http://ydjwxs.yzu.edu.cn/student/courseSelect/selectCourse/checkInputCodeAndSubmit',
        data: formData,
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );

      final json = res.data is String ? jsonDecode(res.data) : res.data;

      if (mounted) {
        Navigator.pop(context);
        _showResultDialog(json);
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("选课请求失败: $e")));
      }
    }
  }

  // 退课
  Future<void> _submitDrop() async {
    _showLoading(context);
    final dio = Client.instance.dio;
    try {
      // 1. 获取退课 Token
      final tokenRes = await dio.get(
        'http://ydjwxs.yzu.edu.cn/student/courseSelect/quitCourse/index',
      );
      final tokenMatch = RegExp(
        r'id="tokenValue"\s+value="(\w+)"',
      ).firstMatch(tokenRes.data.toString());
      final token = tokenMatch?.group(1);

      if (token == null) throw Exception("获取退课令牌失败");

      // 2. 提交
      final formData = {
        "fajhh": widget.fajhh,
        "kch": widget.course.courseCode,
        "kxh": widget.course.classCode,
        "tokenValue": token,
      };

      final res = await dio.post(
        'http://ydjwxs.yzu.edu.cn/student/courseSelect/delCourse/deleteOne',
        data: formData,
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );

      final msg = res.data.toString();

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("退课请求失败: $e")));
      }
    }
  }

  void _showLoading(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => const Center(child: CircularProgressIndicator()),
    );
  }

  void _showResultDialog(Map json) {
    final isSuccess = json['result'] == 'ok';
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(isSuccess ? "选课成功" : "选课失败"),
        content: Text(
          json['msg'] ?? (isSuccess ? "系统返回成功\n(注意:不一定选上了,要看课表和失败信息)" : "未知错误"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text("确定"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final c = widget.course;

    // 直接使用 Course 对象中的剩余量
    final remainingCount = c.remaining;
    final capacityCount = c.capacity;

    // 判断颜色：没余量了显示红色
    final countColor = remainingCount <= 0 ? colorScheme.error : Colors.green;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      color: colorScheme.surfaceContainer, // 保持你的样式
      child: ExpansionTile(
        shape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        onExpansionChanged: (expanded) {
          setState(() => _isExpanded = expanded);
        },
        title: Text(
          c.name,
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text("${c.teacher} · ${c.campus} · ${c.credits}分"),
            Text(
              "${c.courseCode} - ${c.classCode} (${c.type})",
              style: textTheme.labelSmall?.copyWith(color: colorScheme.outline),
            ),
          ],
        ),
        trailing: Container(
          decoration: BoxDecoration(
            color: _isExpanded
                ? colorScheme.primary
                : colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            c.classCode,
            style: TextStyle(
              color: _isExpanded
                  ? colorScheme.onPrimary
                  : colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        children: [
          Divider(
            height: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                _DetailRow(
                  icon: Icons.place_outlined,
                  label: "地点",
                  value: c.location,
                ),
                const SizedBox(height: 8),
                _DetailRow(
                  icon: Icons.date_range_outlined,
                  label: "周次",
                  value: c.weeksDesc,
                ),
                const SizedBox(height: 8),
                _DetailRow(
                  icon: Icons.play_lesson_outlined,
                  label: "课次",
                  value: c.when,
                ),

                const SizedBox(height: 8),
                _DetailRow(
                  icon: Icons.assignment_outlined,
                  label: "考察",
                  value: c.examType,
                ),
                const SizedBox(height: 8),

                Row(
                  children: [
                    Icon(
                      Icons.people_outline,
                      size: 18,
                      color: colorScheme.outline,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      "课余量: ",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      "$remainingCount / $capacityCount",
                      style: TextStyle(
                        color: countColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (remainingCount <= 0)
                      Text(
                        " (已满)",
                        style: TextStyle(
                          color: colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: _submitDrop,
                      style: TextButton.styleFrom(
                        foregroundColor: colorScheme.error,
                      ),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text("退课"),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _submitSelect,
                      icon: const Icon(Icons.add),
                      label: const Text("选课"),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.outline),
        const SizedBox(width: 8),
        Text("$label: ", style: const TextStyle(fontWeight: FontWeight.bold)),
        Expanded(child: Text(value, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

class Course {
  // ==========================================
  // 1. 核心身份标识 (Core Identity)
  // ==========================================
  final String termCode; // 学期代码 (termCode / zxjxjhh)
  final String courseCode; // 课程号 (courseNum / kch) - 如 "10204005"
  final String classCode; // 课序号 (classNum / kxh) - 如 "01"

  // ==========================================
  // 2. 显示信息 (Display Info)
  // ==========================================
  final String name; // 课程名 (kcm)
  final String teacher; // 教师 (skjs) - 已去除 "*"
  final double credits; // 学分 (xf)
  final String category; // 课程大类 (kclbmc) - 如 "专业选修课", "全校任选课"
  final String type; // 修读性质 (kcsxmc) - 如 "选修", "必修", "任选"
  final String examType; // 考核方式 (kslxmc) - 如 "考试", "考查"

  // ==========================================
  // 3. 地点信息 (Location)
  // ==========================================
  final String campus; // 校区 (xqm 优先, 其次 kkxqm)
  final String building; // 教学楼 (jxlm)
  final String room; // 教室 (jasm)

  // ==========================================
  // 4. 时间调度 (Scheduling)
  // ==========================================
  final String weeksDesc; // 周次文字描述 (zcsm) - 如 "1-9周"
  final String weekBitMap; // 周次01位图 (weekLyNum / skzc) - 用于绘制具体的周
  final int dayOfWeek; // 星期几 (weekNum / skxq) - [1-7]
  final int startNode; // 开始节次 (courseStartNum / skjc)
  final int length; // 持续节次长度 (cxjc)

  // ==========================================
  // 5. 选课状态 (Status)
  // ==========================================
  final int capacity; // 课容量 (bkskrl)
  final int remaining; // 课余量 (bkskyl)
  final String selectMode; // 选课模式 (xkmssm) - 如 "直选式", "志愿式"

  static const Map<int, String> weekdays = {
    1: '一',
    2: '二',
    3: '三',
    4: '四',
    5: '五',
    6: '六',
    7: '日',
  };
  Course({
    required this.termCode,
    required this.courseCode,
    required this.classCode,
    required this.name,
    required this.teacher,
    required this.credits,
    required this.category,
    required this.type,
    required this.examType,
    required this.campus,
    required this.building,
    required this.room,
    required this.weeksDesc,
    required this.weekBitMap,
    required this.dayOfWeek,
    required this.startNode,
    required this.length,
    required this.capacity,
    required this.remaining,
    required this.selectMode,
  });

  /// 辅助 Getter: 获取组合后的地点字符串
  String get location => '$campus $building $room'.trim();

  /// 辅助 Getter: 获取组合后的时间
  String get when =>
      '周${weekdays[dayOfWeek] ?? '--'} $startNode-${length == 0 ? 0 : length + startNode - 1}节'
          .trim();

  /// 辅助 Getter: 判断该课程单元是否未安排具体时间（如网络课）
  bool get isUndecided => dayOfWeek == 0 || startNode == 0;

  factory Course.fromJson(Map<String, dynamic> json) {
    // --- 内部工具函数：处理类型转换 ---
    int parseInt(dynamic value) {
      if (value == null) return 0;
      if (value is int) return value;
      if (value is double) return value.toInt();
      if (value is String) return int.tryParse(value) ?? 0;
      return 0;
    }

    double parseDouble(dynamic value) {
      if (value == null) return 0.0;
      if (value is double) return value;
      if (value is int) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? 0.0;
      return 0.0;
    }

    // --- 内部工具函数：清洗教师名称 ---
    // 去除 "* ", "*", 以及多余空格
    String cleanTeacher(String? name) {
      if (name == null || name.isEmpty) return "待定";
      return name.replaceAll('*', '').trim();
    }

    return Course(
      // 1. 核心标识 (兼容两种格式)
      termCode: json['termCode'] ?? json['zxjxjhh'] ?? "",
      courseCode: json['courseNum'] ?? json['kch'] ?? "",
      classCode: json['classNum'] ?? json['kxh'] ?? "",

      // 2. 显示信息
      name: json['kcm'] ?? "未知课程",
      teacher: cleanTeacher(json['skjs']),
      credits: parseDouble(json['xf']),
      category: json['kclbmc'] ?? "", // 如 "专业选修课"
      type: json['kcsxmc'] ?? "", // 如 "选修"
      examType: json['kslxmc'] ?? "", // 如 "考试"
      // 3. 地点 (优先取 xqm，没有则取 kkxqm)
      campus: json['xqm'] ?? json['kkxqm'] ?? "",
      building: json['jxlm'] ?? "",
      room: json['jasm'] ?? "",

      // 4. 时间 (兼容 int 和 String)
      weeksDesc: json['zcsm'] ?? "--",
      weekBitMap: json['weekLyNum'] ?? json['skzc'] ?? "",

      // 星期: 常规课用 weekNum(int), 公选课用 skxq(String)
      dayOfWeek: parseInt(json['weekNum'] ?? json['skxq']),

      // 开始节次: 常规课用 courseStartNum(int), 公选课用 skjc(String)
      startNode: parseInt(json['courseStartNum'] ?? json['skjc']),

      // 持续长度: 都是 cxjc(String)
      length: parseInt(json['cxjc']),

      // 5. 状态
      capacity: parseInt(json['bkskrl']),
      remaining: parseInt(json['bkskyl']),
      selectMode: json['xkmssm'] ?? "",
    );
  }

  @override
  String toString() {
    return '[$courseCode-$classCode] $name ($type/$category) | $teacher | 周$dayOfWeek 第$startNode节 ($length节长) | $room';
  }
}
