import 'package:flutter/material.dart';
import 'package:html/parser.dart' as parser;
import 'package:yleaf/HttpClient/http_client.dart';

class CourseSelectionFailedPage extends StatefulWidget {
  const CourseSelectionFailedPage({super.key});

  @override
  State<CourseSelectionFailedPage> createState() =>
      _CourseSelectionFailedPageState();
}

class _CourseSelectionFailedPageState extends State<CourseSelectionFailedPage> {
  bool _isLoading = true;
  List<FailureRecord> _records = [];
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    final dio = Client.instance.dio;
    try {
      final res = await dio.get(
        'http://ydjwxs.yzu.edu.cn/student/courseSelect/courseSelectFailed/index',
      );

      // 解析 HTML
      final document = parser.parse(res.data.toString());
      // 定位表格行: widget-content -> table -> tbody -> tr
      final rows = document.querySelectorAll('.widget-content table tbody tr');

      final List<FailureRecord> list = [];
      for (var row in rows) {
        final cells = row.children; // 获取所有 td
        // 根据你提供的 HTML，一行应该有 12 个 td (忽略注释)
        if (cells.length >= 11) {
          list.add(FailureRecord.fromElementList(cells));
        }
      }

      if (mounted) {
        setState(() {
          _records = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMsg = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("选课失败记录")),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMsg != null) {
      return Center(child: Text("加载失败: $_errorMsg"));
    }
    if (_records.isEmpty) {
      return const Center(child: Text("暂无记录"));
    }
    //反过来,按时间降序
    _records = _records.reversed.toList();

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _records.length,
      separatorBuilder: (c, i) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = _records[index];
        return _FailureRecordCard(item: item);
      },
    );
  }
}

class _FailureRecordCard extends StatelessWidget {
  final FailureRecord item;

  const _FailureRecordCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // 简单的状态颜色判断
    Color statusColor;
    if (item.status.contains("删除")) {
      statusColor = Colors.orange;
    } else if (item.status.contains("冲突") || item.status.contains("失败")) {
      statusColor = colorScheme.error;
    } else {
      statusColor = Colors.green;
    }

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    item.courseName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: statusColor.withOpacity(0.5)),
                  ),
                  child: Text(
                    item.status,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              "${item.courseCode} - ${item.classCode} | ${item.credits}学分 | ${item.examType}",
              style: TextStyle(color: colorScheme.outline, fontSize: 13),
            ),
            const Divider(height: 24),
            _infoRow(context, "原因", item.reason, isBold: true),
            const SizedBox(height: 4),
            _infoRow(context, "时间", item.operateTime),
            const SizedBox(height: 4),
            _infoRow(context, "操作人", item.operator),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(
    BuildContext context,
    String label,
    String value, {
    bool isBold = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 60,
          child: Text(
            "$label:",
            style: TextStyle(color: Theme.of(context).colorScheme.outline),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ],
    );
  }
}

class FailureRecord {
  final String courseCode; // 课程号 idx 0
  final String courseName; // 课程名 idx 1
  final String classCode; // 课序号 idx 2
  final String credits; // 学分 idx 3
  final String property; // 属性 idx 4
  final String examType; // 考试类型 idx 5
  // idx 6 修读方式 略
  final String status; // 选课状态 idx 7 (删除/冲突)
  final String reason; // 原因 idx 8
  final String operator; // 操作人 idx 9
  final String operateTime; // 时间 idx 10
  final String ip; // IP idx 11

  FailureRecord({
    required this.courseCode,
    required this.courseName,
    required this.classCode,
    required this.credits,
    required this.property,
    required this.examType,
    required this.status,
    required this.reason,
    required this.operator,
    required this.operateTime,
    required this.ip,
  });

  factory FailureRecord.fromElementList(List<dynamic> cells) {
    // 辅助函数：安全获取文本并去除空白
    String getText(int index) {
      if (index >= cells.length) return "";
      return cells[index].text.trim();
    }

    return FailureRecord(
      courseCode: getText(0),
      courseName: getText(1),
      classCode: getText(2),
      credits: getText(3),
      property: getText(4),
      examType: getText(5),
      status: getText(7),
      reason: getText(8),
      operator: getText(9), // 这里可能包含图标文本，直接取 text 会把图标略过保留文字，通常没问题
      operateTime: getText(10),
      ip: getText(11),
    );
  }
}
