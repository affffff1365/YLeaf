import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:yleaf/HttpClient/http_client.dart';
import 'package:flutter/services.dart' show rootBundle;

// 简单的枚举来管理数据源
enum ScheduleSource {
  personal, // 个人课表
  selected, // 选课课表
}

class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key});

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  Schedule? schedule;
  int? realWeek;
  int currentWeek = 0;
  String? semester;
  List? periods;
  late DateTime currentMonday;
  late DateTime currentDate;
  double periodHeight = 64.0;
  String? _errorMsg;

  ScheduleSource _currentSource = ScheduleSource.personal;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initDate();
    _initRequest();
    _initPeriod();
  }

  void _initPeriod() {
    rootBundle.loadString('assets/periods.json').then((str) {
      final json = jsonDecode(str) as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          if (currentDate.month >= 5 && currentDate.month < 10) {
            periods = json['spring'];
          } else {
            periods = json['autumn'];
          }
        });
      }
    });
  }

  Future<void> _fetchSchedule(ScheduleSource source) async {
    setState(() => _isLoading = true);
    final dio = Client.instance.dio;
    String url = source == ScheduleSource.personal
        ? 'http://ydjwxs.yzu.edu.cn/student/courseSelect/thisSemesterCurriculum/ajaxStudentSchedule/callback'
        : 'http://ydjwxs.yzu.edu.cn/student/courseSelect/thisSemesterCurriculum/callback';

    try {
      final response = await dio.get(url);
      // 处理可能的 String/Map 返回类型差异
      final data = response.data is String
          ? jsonDecode(response.data)
          : response.data;

      if (mounted) {
        setState(() {
          schedule = Schedule.fromJson(data);
          schedule!.toSequences();
          _currentSource = source;
          _isLoading = false;
        });
      }

      if (mounted) {
        setState(() => _isLoading = false);
      }
    } on Exception catch (e) {
      _errorMsg = e.toString();
    }
  }

  void _initRequest() async {
    _errorMsg = null;
    _isLoading = true;
    try {
      final dio = Client.instance.dio;
      // 获取周次和学期信息
      final response = await dio.get('http://ydjwxs.yzu.edu.cn/sigin');
      final reg = RegExp(r'(\d{4}-\d{4} .).*?第(\d{1,2})周');
      final match = reg.firstMatch(response.data.toString());
      if (match != null && mounted) {
        setState(() {
          realWeek = int.parse(match.group(2) ?? '0');
          currentWeek = realWeek ?? 1;
          semester = match.group(1);
          // 默认加载个人课表
        });
      }
      _fetchSchedule(ScheduleSource.personal);
    } on Exception catch (e) {
      _errorMsg = e.toString();
    }
  }

  void _initDate() {
    currentDate = DateTime.now();
    currentMonday = currentDate.subtract(
      Duration(days: currentDate.weekday - 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    // 推算开学日期用于红线显示 (简单倒推)
    final DateTime semesterStartDate = currentMonday.subtract(
      Duration(days: (currentWeek - 1) * 7),
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '第 $currentWeek 周',
                  style: textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                if (currentWeek == realWeek)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      "当前",
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            Text(
              // 显示当前源的标题
              _currentSource == ScheduleSource.personal
                  ? '当前 · $semester'
                  : '选课  · $semester',
              style: textTheme.labelSmall?.copyWith(color: colorScheme.outline),
            ),
          ],
        ),
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () {
            Scaffold.of(context).openDrawer();
          },
        ),
        actions: [
          IconButton(
            onPressed: currentWeek > 1
                ? () => setState(() => currentWeek--)
                : null,
            onLongPress: () => currentWeek != realWeek
                ? setState(() => currentWeek = realWeek ?? 1)
                : null,
            icon: const Icon(Icons.chevron_left_rounded),
            tooltip: '前一周',
          ),
          IconButton(
            onPressed: currentWeek < 20
                ? () => setState(() => currentWeek++)
                : null,
            onLongPress: () => currentWeek != realWeek
                ? setState(() => currentWeek = realWeek ?? 1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded),
            tooltip: '后一周',
          ),
          PopupMenuButton<ScheduleSource>(
            icon: const Icon(Icons.date_range_outlined),
            tooltip: "切换课表视图",
            initialValue: _currentSource,
            onSelected: (source) {
              if (_currentSource != source) {
                _fetchSchedule(source);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: ScheduleSource.personal,
                child: Text("本学期课表"),
              ),
              const PopupMenuItem(
                value: ScheduleSource.selected,
                child: Text("选课课表"),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _errorMsg != null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.grey),
                  const SizedBox(height: 8),
                  Text(_errorMsg!),
                  TextButton(onPressed: _initRequest, child: const Text("重试")),
                ],
              ),
            )
          : Column(
              children: [
                DateHeader(monday: currentMonday, current: currentDate),
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : schedule == null
                      ? const Center(child: Text("暂无数据"))
                      : SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (periods != null)
                                TimeColumn(
                                  periods: periods!,
                                  height: periodHeight,
                                ),

                              if (periods != null && schedule != null)
                                Expanded(
                                  child: SizedBox(
                                    height: periods!.length * periodHeight,
                                    child: Stack(
                                      children: [
                                        //背景网格线
                                        GridLines(
                                          length: periods!.length,
                                          height: periodHeight,
                                        ),

                                        // 显示课程表
                                        CourseCards(
                                          courses: schedule!.sequences,
                                          currentWeek: currentWeek,
                                          rowHeight: periodHeight,
                                        ),

                                        // 红线指示器
                                        if (currentWeek == realWeek)
                                          IgnorePointer(
                                            child: CurrentTimeIndicator(
                                              rowHeight: periodHeight,
                                              periods: periods!,
                                              currentWeek: realWeek ?? 1,
                                              semesterStartDate:
                                                  semesterStartDate,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}

//横向时间轴
class DateHeader extends StatelessWidget {
  const DateHeader({super.key, required this.monday, required this.current});
  final DateTime monday;
  final DateTime current;
  static const List<String> weekDays = [
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        //月份
        Container(
          alignment: Alignment.center,
          width: 36.0,
          height: 36.0,
          child: Text(
            "${monday.month}",
            style: textTheme.labelMedium!.copyWith(
              color: colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        // 星期
        ...List.generate(7, (index) {
          DateTime dayDate = monday.add(Duration(days: index));
          bool isToday = current.day == dayDate.day;
          return Expanded(
            child: Column(
              children: [
                //显示周几
                Text(
                  weekDays[index],
                  style: textTheme.labelSmall!.copyWith(
                    color: isToday
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                    fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                Container(
                  alignment: Alignment.center,
                  margin: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isToday
                        ? colorScheme.primaryContainer
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    "${dayDate.day}",
                    style: textTheme.titleSmall!.copyWith(
                      fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                      color: isToday
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

//纵向时间轴
class TimeColumn extends StatelessWidget {
  const TimeColumn({super.key, required this.periods, this.height = 64.0});
  final double height;
  final List periods;
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      width: 36.0,
      child: Column(
        children: periods.map((period) {
          period as Map;
          return SizedBox(
            height: height,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  period['period'] as String,
                  style: textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  period['start'] as String,
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.outline.withAlpha(200),
                  ),
                ),
                Text(
                  period['end'] as String,
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.outline.withAlpha(200),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

//装饰用的网格线
class GridLines extends StatelessWidget {
  const GridLines({super.key, required this.length, this.height = 64.0});
  final int length; //决定grid有多少行
  final double height; //决定grid一行隔多少
  @override
  Widget build(BuildContext context) {
    final dividerColor = Theme.of(
      context,
    ).colorScheme.outlineVariant.withAlpha(130);
    return Column(
      children: List.generate(length, (i) {
        return Container(
          height: height,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: dividerColor, width: 0.5)),
          ),
        );
      }),
    );
  }
}

//一堆课程卡片,规划位置
class CourseCards extends StatelessWidget {
  const CourseCards({
    super.key,
    required this.courses,
    required this.currentWeek,
    required this.rowHeight,
  });

  final List<List<Course>> courses;
  final int currentWeek;
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(7, (dayIndex) {
        int weekday = dayIndex + 1;
        var coursesInDay = courses[dayIndex];

        return Expanded(
          child: Stack(
            children: [
              // 使用 expand 展平列表
              ...coursesInDay.expand<Widget>((course) {
                // 获取这门课当天所有的节次
                final todaysSlots = course.getWhenWheresOf(weekday);

                // 准备一个列表来存放这门课当天要显示的卡片
                List<Widget> visibleSlots = [];

                for (var ww in todaysSlots) {
                  final String bitmask = ww.classWeekBitmask;
                  final int currentWeekIndex = currentWeek - 1; // 转换为0起始索引

                  // 1. 寻找有效课程周期的起止点 (Trim)
                  // 如果全是0或为空，indexOf 返回 -1
                  final int firstOneIndex = bitmask.indexOf('1');
                  final int lastOneIndex = bitmask.lastIndexOf('1');

                  // 如果该课程没有任何上课周次 (全是0)，直接跳过
                  if (firstOneIndex == -1) continue;

                  // 2. 核心逻辑：不在 Trim 范围内的(头部0和尾部0)，直接不生成 Widget
                  if (currentWeekIndex < firstOneIndex - 1 ||
                      currentWeekIndex > lastOneIndex) {
                    continue;
                  }

                  // 3. 计算是否为激活状态 (半透明逻辑)
                  bool isActive = false;

                  // 安全检查：防止 currentWeek 超过 bitmask 长度 (虽然极少见)
                  if (currentWeekIndex >= 0 &&
                      currentWeekIndex < bitmask.length) {
                    isActive = bitmask[currentWeekIndex] == '1';
                  }

                  // 生成卡片并添加到列表
                  visibleSlots.add(
                    Positioned(
                      top: (ww.startIndex - 1) * rowHeight + 1.5,
                      height: ww.courseLength * rowHeight - 3,
                      left: 1.5,
                      right: 1.5,
                      child: isActive
                          ? CourseCard(course: course, whenWhere: ww)
                          : Opacity(
                              opacity: 0.3,
                              child: CourseCard(course: course, whenWhere: ww),
                            ),
                    ),
                  );
                }

                return visibleSlots;
              }),
            ],
          ),
        );
      }),
    );
  }
}

//一张课程卡片,样式
class CourseCard extends StatelessWidget {
  final Course course;
  final WhenWhere whenWhere;

  const CourseCard({super.key, required this.course, required this.whenWhere});

  @override
  Widget build(BuildContext context) {
    final bg = course.getDynamicColor(context);
    final fg = course.getDynamicTextColor(context);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8), // MD3 风格小圆角
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          showModalBottomSheet(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (context) =>
                _CourseDetailSheet(course: course, whenWhere: whenWhere),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center, // 垂直居中
            children: [
              Text(
                course.name,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: fg,
                  height: 1.1,
                ),
              ),
              if (whenWhere.room.isNotEmpty) ...[
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: fg.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    whenWhere.room,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8,
                      color: fg.withValues(alpha: 0.9),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// 当前时间指示器 (红线)
class CurrentTimeIndicator extends StatefulWidget {
  final double rowHeight;
  // 这里直接接收本地的 List，不再强制要求是网络那种 Map<String,String>
  final List periods;
  final int currentWeek;
  final DateTime semesterStartDate;

  const CurrentTimeIndicator({
    super.key,
    required this.rowHeight,
    required this.periods, // 改名，直接叫 periods
    required this.currentWeek,
    required this.semesterStartDate,
  });

  @override
  State<CurrentTimeIndicator> createState() => _CurrentTimeIndicatorState();
}

class _CurrentTimeIndicatorState extends State<CurrentTimeIndicator> {
  Timer? _timer;
  double? _yPosition;
  int _todayWeekday = -1;

  @override
  void initState() {
    super.initState();
    _updatePosition();
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _updatePosition(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updatePosition() {
    final now = DateTime.now();
    double? newY = _calculateY(now);
    if (mounted) {
      setState(() {
        _todayWeekday = now.weekday;
        _yPosition = newY;
      });
    }
  }

  double? _calculateY(DateTime now) {
    int currentMins = now.hour * 60 + now.minute;
    var periods = widget.periods;
    if (periods.isEmpty) return null;

    // 修改：适配本地数据的解析函数 (格式 "08:00")
    int parse(String t) {
      final parts = t.split(':');
      if (parts.length != 2) return 0;
      return int.parse(parts[0]) * 60 + int.parse(parts[1]);
    }

    // 此时 period 是 Map<String, dynamic>
    int startOfDay = parse(periods.first['start']);
    int endOfDay = parse(periods.last['end']);

    if (currentMins < startOfDay - 30) return null;
    if (currentMins > endOfDay + 30) return null;

    for (int i = 0; i < periods.length; i++) {
      int start = parse(periods[i]['start']);
      int end = parse(periods[i]['end']);

      // 在课中
      if (currentMins >= start && currentMins <= end) {
        double progress = (currentMins - start) / (end - start);
        return (i + progress) * widget.rowHeight;
      }

      // 在课间
      if (i < periods.length - 1) {
        int nextStart = parse(periods[i + 1]['start']);
        if (currentMins > end && currentMins < nextStart) {
          // 位于两节课中间，直接显示在下一节课的开始线上，或者两节课中间
          // 这里简单处理：显示在上一节课结束的位置（即这一行的最底部）
          return (i + 1) * widget.rowHeight;
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_yPosition == null) return const SizedBox.shrink();
    return CustomPaint(
      size: Size.infinite,
      painter: _LinePainter(
        y: _yPosition!,
        weekday: _todayWeekday,
        color: Theme.of(context).colorScheme.error,
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  final double y;
  final int weekday;
  final Color color;
  _LinePainter({required this.y, required this.weekday, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (weekday < 1 || weekday > 7) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.fill;

    double colWidth = size.width / 7;
    double startX = (weekday - 1) * colWidth;
    double endX = startX + colWidth;

    // 画横线
    canvas.drawLine(Offset(startX, y), Offset(endX, y), paint);
    // 画左侧小圆球指示器
    canvas.drawCircle(Offset(startX, y), 3.5, paint);
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.y != y || old.weekday != weekday || old.color != color;
}

// 底部 Sheet 组件，用于 CourseCard 点击
class _CourseDetailSheet extends StatelessWidget {
  final Course course;
  final WhenWhere whenWhere;

  const _CourseDetailSheet({
    super.key,
    required this.course,
    required this.whenWhere,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    // 组合课程号与课序号 (例如: 21102111-04)
    final fullCourseId = "${course.courseNumber}-${course.sequenceNumber}";

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min, // 关键：适应内容高度
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. 标题区域
          Text(
            course.name,
            style: textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),

          // 2. 标签组 (Chips) - 紧凑显示
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SimpleTag(
                text: course.property,
                color: colorScheme.primaryContainer,
                textColor: colorScheme.onPrimaryContainer,
              ),
              _SimpleTag(
                text: "${course.credits}学分",
                color: colorScheme.secondaryContainer,
                textColor: colorScheme.onSecondaryContainer,
              ),
              if (course.examType.isNotEmpty)
                _SimpleTag(
                  text: course.examType,
                  color: colorScheme.tertiaryContainer,
                  textColor: colorScheme.onTertiaryContainer,
                ),
              if (course.category.isNotEmpty)
                _SimpleTag(
                  text: course.category,
                  color: colorScheme.surfaceContainerHighest,
                  textColor: colorScheme.onSurfaceVariant,
                ),
            ],
          ),

          const SizedBox(height: 24),

          // 3. 核心信息卡片 (带背景，突出显示)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer, // 柔和的背景色
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                _InfoRow(
                  icon: Icons.access_time_filled_rounded,
                  label: "时间",
                  value:
                      "${whenWhere.weekDescription} ${_weekdayToString(whenWhere.weekday)} ${whenWhere.startIndex}-${whenWhere.startIndex + whenWhere.courseLength - 1}节",
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1),
                ),
                _InfoRow(
                  icon: Icons.location_on_rounded,
                  label: "地点",
                  value:
                      "${whenWhere.regionName} ${whenWhere.building} ${whenWhere.room}",
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1),
                ),
                _InfoRow(
                  icon: Icons.person_rounded,
                  label: "教师",
                  value: course.teacher,
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // 4. 次要信息 (可滑动区域)
          Flexible(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "其他信息",
                    style: textTheme.labelLarge?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  // 将课程号和序号合并显示
                  _DetailRow(label: "课程编号", value: fullCourseId, isMono: true),
                  if (course.studyMode.isNotEmpty)
                    _DetailRow(label: "修读方式", value: course.studyMode),
                  // 如果有其他不想太占位置的信息，都可以加在这里

                  // 底部留白，防止到底部太挤
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _weekdayToString(int weekday) {
    const map = {1: '周一', 2: '周二', 3: '周三', 4: '周四', 5: '周五', 6: '周六', 7: '周日'};
    return map[weekday] ?? '';
  }
}

// ---- 轻量级辅助组件 (为了保持代码整洁) ----

class _SimpleTag extends StatelessWidget {
  final String text;
  final Color color;
  final Color textColor;

  const _SimpleTag({
    required this.text,
    required this.color,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isMono;

  const _DetailRow({
    required this.label,
    required this.value,
    this.isMono = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              // 如果是课程号，使用等宽字体看起来更专业
              fontFamily: isMono ? "Monospace" : null,
            ),
          ),
        ],
      ),
    );
  }
}
// ---------------------- 数据模型 ----------------------

class Schedule {
  final List<Course> courses;
  List<List<Course>> sequences = [];
  Schedule({required this.courses});

  factory Schedule.fromJson(Map<String, dynamic> json) {
    List<Course> parsedCourses = [];
    if (json['xkxx'] != null && (json['xkxx'] as List).isNotEmpty) {
      var courseMap = json['xkxx'][0] as Map<String, dynamic>;
      courseMap.forEach((key, value) {
        if (value is Map<String, dynamic>) {
          List<WhenWhere> whenWheres = [];
          if (value['timeAndPlaceList'] != null) {
            for (var tp in value['timeAndPlaceList']) {
              whenWheres.add(WhenWhere.fromJson(tp));
            }
          }
          if (whenWheres.isNotEmpty) {
            parsedCourses.add(Course.fromJson(value, whenWheres));
          }
        }
      });
    }

    return Schedule(courses: parsedCourses);
  }
  List<List<Course>> toSequences() {
    //转化为按周次排序的序列
    sequences = List.generate(7, (dayIndex) {
      //筛选符合周次要求的课程
      List<Course> list = courses
          .where((course) => course.isWeekday(dayIndex + 1))
          .toList();
      return list;
    });
    return sequences;
  }
}

class Course {
  final String name;
  final String teacher;
  final String property;
  final String credits;
  final List<WhenWhere> whenWheres;
  final String courseNumber; // 课程代码 (21102111)
  final String sequenceNumber; // 课序号 (04)
  final String category; // 课程类别 (学科基础课)
  final String examType; // 考试类型 (考试/考查)
  final String studyMode; // 修读方式 (正常)

  Course({
    required this.name,
    required this.teacher,
    required this.property,
    required this.credits,
    required this.whenWheres,
    required this.courseNumber,
    required this.sequenceNumber,
    required this.category,
    required this.examType,
    required this.studyMode,
  });

  factory Course.fromJson(
    Map<String, dynamic> json,
    List<WhenWhere> whenWheres,
  ) {
    // 解析嵌套的 id 对象
    String cNum = "";
    String cSeq = "";
    if (json['id'] != null && json['id'] is Map) {
      cNum = json['id']['coureNumber']?.toString() ?? "";
      cSeq = json['id']['coureSequenceNumber']?.toString() ?? "";
    } else {
      // 备用方案：有时候数据可能不在id对象里，视具体API而定
      cNum = json['coureNumber']?.toString() ?? "";
      cSeq = json['coureSequenceNumber']?.toString() ?? "";
    }

    return Course(
      name: json['courseName'] ?? "未知课程",
      teacher: (json['attendClassTeacher'] ?? "")
          .toString()
          .replaceAll("*", "")
          .trim(),
      property: json['coursePropertiesName'] ?? "",
      credits: (json['unit'] ?? 0).toString(),
      whenWheres: whenWheres,
      // 新增字段解析
      courseNumber: cNum,
      sequenceNumber: cSeq,
      category: json['courseCategoryName'] ?? "",
      examType: json['examTypeName'] ?? "",
      studyMode: json['studyModeName'] ?? "",
    );
  }
  bool isWeekday(int weekday) {
    return whenWheres.any((e) => e.weekday == weekday);
  }

  List<WhenWhere> getWhenWheresOf(int weekday) {
    return whenWheres.where((e) => e.weekday == weekday).toList();
  }

  Color getDynamicColor(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final seeds = [
      Colors.blue,
      Colors.teal,
      Colors.indigo,
      Colors.deepPurple,
      Colors.orange,
      Colors.pink,
      Colors.green,
      Colors.cyan,
    ];
    final seed = seeds[name.hashCode.abs() % seeds.length];

    if (isDark) {
      // 深色模式：使用较深的背景，确保文字可读
      return Color.alphaBlend(
        seed.withValues(alpha: 0.3),
        colorScheme.surfaceContainerHighest,
      );
    } else {
      // 浅色模式：类似 PrimaryContainer 的淡色
      return Color.alphaBlend(
        seed.withValues(alpha: 0.15),
        colorScheme.surface,
      );
    }
  }

  Color getDynamicTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final seeds = [
      Colors.blue,
      Colors.teal,
      Colors.indigo,
      Colors.deepPurple,
      Colors.orange,
      Colors.pink,
      Colors.green,
      Colors.cyan,
    ];
    final seed = seeds[name.hashCode.abs() % seeds.length];

    if (isDark) {
      // 深色模式下文字要亮，取 seed 的浅色变体
      return seed.shade100;
    } else {
      // 浅色模式下文字要深，取 seed 的深色变体
      return seed.shade900;
    }
  }
}

class WhenWhere {
  final int weekday;
  final int startIndex;
  final int courseLength;
  final String building;
  final String room;
  final String weekDescription;
  final String classWeekBitmask;
  final String regionName;

  WhenWhere({
    required this.weekday,
    required this.startIndex,
    required this.courseLength,
    required this.building,
    required this.room,
    required this.weekDescription,
    required this.classWeekBitmask,
    required this.regionName,
  });

  factory WhenWhere.fromJson(Map<String, dynamic> json) {
    return WhenWhere(
      weekday: json['classDay'] ?? 1,
      startIndex: json['classSessions'] ?? 1,
      courseLength: json['continuingSession'] ?? 2,
      building: json['teachingBuildingName'] ?? "",
      room: json['classroomName'] ?? "",
      weekDescription: json['weekDescription'] ?? "",
      classWeekBitmask: json['classWeek'] ?? "",
      regionName: json['campusName'] ?? "",
    );
  }
}
