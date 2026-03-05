import 'package:flutter/material.dart';
import 'package:yleaf/HttpClient/http_client.dart';
import 'package:yleaf/Widgets/PageState.dart';

class SearchScorePage extends StatefulWidget {
  const SearchScorePage({super.key});

  @override
  State<SearchScorePage> createState() => _SearchScorePageState();
}

class _SearchScorePageState extends State<SearchScorePage>
    with StateMixin, SingleTickerProviderStateMixin {
  static List<CourseRecord> courseRecords = [];
  static List<CourseRecord> filteredRecords = [];
  static List<String> terms = [];
  static String? selectedTerm;
  static String? _html;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  late AnimationController _menu_arrow_controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 300),
  );
  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);

    refresh(cache: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      if (query.isEmpty) {
        filteredRecords = courseRecords;
      } else {
        filteredRecords = courseRecords.where((record) {
          return record.courseName.toLowerCase().contains(query);
        }).toList();
      }
    });
  }

  void _toggleSearch() {
    ///收起搜索栏,默认会清空数据
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _menu_arrow_controller.reverse();
        _searchController.clear();
        filteredRecords = courseRecords;
      } else {
        _menu_arrow_controller.forward();
      }
    });
  }

  @override
  Future<void> refresh({String? passInterm, bool cache = false}) async {
    super.refresh();
    try {
      final dio = Client.instance.dio;
      if (!cache || _html == null) {
        // 登录教务系统
        await dio.get('http://ydjwxs.yzu.edu.cn/sigin');

        final res = await dio.get(
          'http://ydjwxs.yzu.edu.cn/student/integratedQuery/scoreQuery/allTermScores/index',
        );
        // 获取查询分数页面信息
        _html = res.data.toString();
      }
      //如果terms为空,就获取terms
      if (!cache || terms.isEmpty) {
        final regForTerms = RegExp(r'<option value="(\d{4}-\d{4}-\d-\d)');
        final matchForTerms = regForTerms.allMatches(_html!);
        if (matchForTerms.isEmpty) throw Exception('获取不到关于成绩的学期信息  ${_html}');
        terms = matchForTerms.map((match) => match.group(1)!).toList();
      }

      if ((passInterm != null && passInterm == selectedTerm) ||
          (passInterm == null && selectedTerm != null))
        if (cache) return;
      //优先选择传入的,否则用之前缓存的,没有就默认terms第一个兜底
      selectedTerm = passInterm ?? selectedTerm ?? terms[0];
      final reg2 = RegExp(
        r'/student/integratedQuery/scoreQuery/.*?/allTermScores/data',
      );
      final match2 = reg2.firstMatch(_html!);

      if (match2 == null) {
        throw Exception("无法获取成绩查询接口 URL (${_html})");
      }
      final url = match2.group(0);

      // 拼接url,并且查询成绩
      final res = await dio.post(
        'http://ydjwxs.yzu.edu.cn$url',
        data: {
          "zxjxjhh": selectedTerm ?? '',
          "cjlx": "1",
          "kch": "",
          "kcm": "",
          "pageNum": "1",
          "pageSize": "300",
        },
      );

      List list = (res.data as Map)['list']['records'] ?? [];
      final newList = list
          .map((record) => CourseRecord.fromJson(record))
          .toList();
      if (mounted)
        setState(() {
          courseRecords = newList;
          _onSearchChanged();
        });
    } on Exception catch (e, s) {
      if (mounted)
        setState(() {
          exception = e;
          stackTrace = s;
        });
    } finally {
      if (mounted)
        setState(() {
          isloading = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                style: Theme.of(context).textTheme.bodyLarge,
                decoration: const InputDecoration(
                  hintText: '搜索课程名称...',
                  border: InputBorder.none,
                ),
              )
            : const Text('成绩查询'),
        leading: IconButton(
          onPressed: _isSearching
              ? _toggleSearch
              : Scaffold.of(context).openDrawer,
          icon: AnimatedIcon(
            icon: AnimatedIcons.menu_arrow,
            progress: _menu_arrow_controller,
          ),
        ),

        actions: _isSearching
            ? [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _toggleSearch();
                  },
                ),
              ]
            : [
                IconButton(
                  icon: const Icon(Icons.search),
                  tooltip: "搜索课程",
                  onPressed: _toggleSearch,
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.filter_list),
                  tooltip: "切换学期",
                  initialValue: selectedTerm,
                  onSelected: (String term) {
                    refresh(passInterm: term);
                  },
                  itemBuilder: (BuildContext context) {
                    final List<PopupMenuEntry<String>> items = [
                      const PopupMenuItem<String>(
                        value: "",
                        child: Text("全部学期"),
                      ),
                      const PopupMenuDivider(),
                    ];
                    items.addAll(
                      terms.map((String term) {
                        return PopupMenuItem<String>(
                          value: term,
                          child: Text(
                            term.endsWith('-2-1')
                                ? term.replaceAll('-2-1', '学年春')
                                : term.replaceAll('-1-1', '学年秋'),
                          ),
                        );
                      }),
                    );
                    return items;
                  },
                ),
              ],
      ),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: buildState(
          filteredRecords.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: _isSearching
                        ? [const Text("未找到匹配的课程")]
                        : [
                            const Text('暂无成绩数据'),
                            TextButton(
                              onPressed: refresh,
                              child: const Text('重试'),
                            ),
                          ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filteredRecords.length + 1,
                  itemBuilder: (context, index) {
                    // 如果是第0项，渲染概览卡片
                    if (index == 0) {
                      return _ScoreSummaryCard(records: filteredRecords);
                    }
                    // 否则渲染成绩卡片（注意索引要减1）
                    return ScoreCard(record: filteredRecords[index - 1]);
                  },
                ),
        ),
      ),
    );
  }
}

/// 成绩概览卡片（计算逻辑在这里）
class _ScoreSummaryCard extends StatelessWidget {
  final List<CourseRecord> records;

  const _ScoreSummaryCard({required this.records});

  /// 核心算法：根据扬大规则计算单科绩点
  double _getPoint(String scoreStr) {
    // 五分制成绩绩点计算,感觉不需要
    // if (scoreStr.contains('优') || scoreStr.toUpperCase() == 'A') return 4.5;
    // if (scoreStr.contains('良') || scoreStr.toUpperCase() == 'B') return 3.5;
    // if (scoreStr.contains('中') || scoreStr.toUpperCase() == 'C') return 2.5;
    // if (scoreStr.contains('不及格') || scoreStr.toUpperCase() == 'F') return 0.0;
    // if (scoreStr.contains('及格') || scoreStr.toUpperCase() == 'D') return 1.5;
    //百分制成绩绩点计算
    double? score = double.tryParse(scoreStr);
    if (score != null) {
      if (score < 60) return 0.0;
      return (score - 50) / 10.0;
    }

    return 0.0; // 无法识别则按0处理
  }

  @override
  Widget build(BuildContext context) {
    double totalCredits = 0.0;
    double totalPoints = 0.0;
    int courseCount = 0;

    for (var record in records) {
      double credit = double.tryParse(record.credits) ?? 0.0;
      // 只有学分大于0才计算
      if (credit > 0) {
        double point = _getPoint(record.score);
        // 如果 point 是 -1 (例如合格/不合格课程)，通常不纳入GPA计算分母
        if (point >= 0) {
          totalPoints += point * credit;
          totalCredits += credit;
          courseCount++;
        }
      }
    }

    // 计算平均绩点
    double gpa = totalCredits > 0 ? totalPoints / totalCredits : 0.0;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: 100),
      child: Card(
        color: colorScheme.primaryContainer,
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "平均学分绩点 (百分制GPA)",
                    style: textTheme.labelMedium?.copyWith(
                      color: colorScheme.onPrimaryContainer.withAlpha(200),
                    ),
                  ),
                  Text(
                    gpa.toStringAsFixed(3), // 保留3位小数
                    style: textTheme.headlineLarge?.copyWith(
                      color: colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              VerticalDivider(thickness: 1, color: Colors.grey.withAlpha(100)),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "统计课程 / 总学分",
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onPrimaryContainer.withAlpha(200),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "$courseCount",
                        style: textTheme.headlineSmall?.copyWith(
                          color: colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        ' / ',
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.onPrimaryContainer.withAlpha(200),
                        ),
                      ),
                      Text(
                        totalCredits.toStringAsFixed(1), // 去掉多余的0
                        style: textTheme.headlineSmall?.copyWith(
                          color: colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ScoreCard extends StatelessWidget {
  const ScoreCard({super.key, required this.record});

  final CourseRecord record;

  bool get _isPass {
    if (double.tryParse(record.score) == null) {
      // 包含 不及格, 不合格, 且不包含 合格(合格是过的)
      return !record.score.contains("不及格") && !record.score.contains("不合格");
    }
    final scoreNum = double.tryParse(record.score) ?? 0;
    return scoreNum >= 60;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      color: _isPass
          ? colorScheme.primary.withAlpha(5)
          : colorScheme.errorContainer.withAlpha(100),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    record.courseName,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    record.academicTermName,
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.class_outlined,
                        size: 14,
                        color: colorScheme.outline,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        "${record.courseAttributeName.isEmpty ? '未知' : record.courseAttributeName} · ${record.credits}学分",
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.outline,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Card(
                  elevation: 0,
                  color: _isPass
                      ? colorScheme.primaryContainer
                      : colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 10,
                    ),
                    child: Text(
                      record.score,
                      style: textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: _isPass
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.error,
                      ),
                    ),
                  ),
                ),

                if (!_isPass && record.notPassReason.isNotEmpty)
                  Text(
                    record.notPassReason,
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.error,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class CourseRecord {
  /// 学年学期号 (ZXJXJHH)
  final String academicTermCode;

  /// 学年学期名 (ZXJXJHM)
  final String academicTermName;

  /// 课程号 (KCH)
  final String courseCode;

  /// 课序号 (KXH)
  final String courseSequenceNumber;

  /// 考试时间 (KSSJ)
  final String examDate;

  /// 录入状态代码 (LRZTDM)
  final String entryStatusCode;

  /// 课程属性代码 (KCSXDM)
  final String courseAttributeCode;

  /// 考试类型代码 (KSLXDM) - 可能为空
  final String? examTypeCode;

  /// 成绩录入方式代码 (CJLRFSDM)
  final String scoreEntryMethodCode;

  /// 课程成绩 (KCCJ)
  final String score;

  /// 等级成绩/绩点 (DJCJ)
  final String gradePointScore;

  /// 课程名 (KCM)
  final String courseName;

  /// 英文课程名 (YWKCM)
  final String englishCourseName;

  /// 学分 (XF)
  final String credits;

  /// 学时 (XS)
  final String classHours;

  /// 课程属性名称 (KCSXMC)
  final String courseAttributeName;

  /// 考试类型名称 (KCLXMC) - 可能为空
  final String? examTypeName;

  /// 等级名 (DJM)
  final String gradeLevel;

  /// 行号 (RN)
  final String rowNumber;

  ///未通过原因 (WTGYYSM)
  final String notPassReason;

  CourseRecord({
    required this.academicTermCode,
    required this.academicTermName,
    required this.courseCode,
    required this.courseSequenceNumber,
    required this.examDate,
    required this.entryStatusCode,
    required this.courseAttributeCode,
    this.examTypeCode,
    required this.scoreEntryMethodCode,
    required this.score,
    required this.gradePointScore,
    required this.courseName,
    required this.englishCourseName,
    required this.credits,
    required this.classHours,
    required this.courseAttributeName,
    this.examTypeName,
    required this.gradeLevel,
    required this.rowNumber,
    required this.notPassReason,
  });

  factory CourseRecord.fromJson(Map<String, dynamic> json) {
    return CourseRecord(
      academicTermCode: json['ZXJXJHH'] as String? ?? '',
      academicTermName: json['ZXJXJHM'] as String? ?? '',
      courseCode: json['KCH'] as String? ?? '',
      courseSequenceNumber: json['KXH'] as String? ?? '',
      examDate: json['KSSJ'] as String? ?? '',
      entryStatusCode: json['LRZTDM'] as String? ?? '',
      courseAttributeCode: json['KCSXDM'] as String? ?? '',
      examTypeCode: (json['KSLXDM'] as String?)?.isEmpty == true
          ? null
          : json['KSLXDM'],
      scoreEntryMethodCode: json['CJLRFSDM'] as String? ?? '',
      score: json['KCCJ'] as String? ?? '',
      gradePointScore: removeUnderline(json['DJCJ'] as String? ?? ''),
      courseName: json['KCM'] as String? ?? '',
      englishCourseName: json['YWKCM'] as String? ?? '',
      credits: addZero(json['XF'] as String? ?? ''),
      classHours: json['XS'] as String? ?? '',
      courseAttributeName: json['KCSXMC'] as String? ?? '',
      examTypeName: (json['KCLXMC'] as String?)?.isEmpty == true
          ? null
          : json['KCLXMC'],
      gradeLevel: json['DJM'] as String? ?? '',
      rowNumber: json['RN'] as String? ?? '',
      notPassReason: json['WTGYYSM'] as String? ?? '',
    );
  }
  static String addZero(String str) {
    //给学分添加0,因为有.5这种
    return str.startsWith('.') ? '0' + str : str;
  }

  static String removeUnderline(String str) {
    //移除绩点前面的-
    return str.startsWith('-') ? str.substring(1) : str;
  }
}
