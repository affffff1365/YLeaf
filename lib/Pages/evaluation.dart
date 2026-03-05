import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:yleaf/HttpClient/http_client.dart';
import 'package:yleaf/Widgets/PageState.dart';

class EvaluationPage extends StatefulWidget {
  const EvaluationPage({super.key});

  @override
  State<EvaluationPage> createState() => _EvaluationPageState();
}

class _EvaluationPageState extends State<EvaluationPage> with StateMixin {
  static List<CourseInfo> data = [];
  static String? _csrf;

  @override
  void initState() {
    super.initState();
    refresh(cache: true);
  }

  Future<void> refresh({bool cache = false}) async {
    super.refresh();
    final dio = Client.instance.dio;
    try {
      // 如果没有csrf就登录来获取
      if (_csrf == null) {
        final res = await dio.get(
          'https://jxpg.yzu.edu.cn/Student/StudentEvaluation',
        );
        final reg = RegExp(
          r'name="__RequestVerificationToken" type="hidden" value="(.*?)"',
        );
        // 获取csrf
        final match = reg.firstMatch(res.data.toString());
        // 浅浅判断是否存在csrf
        if (match == null) throw Exception("评教页面的csrf获取失败  (${res.data})");
        _csrf = match.group(1)!;
      }

      //csrf存在,而且data为空就尝试获取评教列表
      if (!cache || data.isEmpty) {
        final res_ = await dio.post(
          'https://jxpg.yzu.edu.cn/Student/StudentEvaluation/GetList',
          data: {
            "__RequestVerificationToken": _csrf,
            "columns": "teacher_dwmc,kcmc,kcdm,kxh,kclxmc,teacher_xm,rkjs",
            "pagesize": 114514,
            "showPage": 114514,
            "orderBy": [],
          },
        );
        String a = res_.data.toString();
        final list = jsonDecode(a)['rows'] as List;
        //保存教评列表
        if (mounted)
          setState(() {
            data = list.map((e) => CourseInfo.fromJson(e)).toList();
          });
      }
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

  Future<bool> evaluate(
    String courseCode,
    String classSectionCode,
    String teacherId,
    String comment,
  ) async {
    final dio = Client.instance.dio;
    try {
      final res = await dio.post(
        'https://jxpg.yzu.edu.cn/Student/StudentEvaluationView/Save',
        data: {
          "kcdm": courseCode,
          "kxh": classSectionCode,
          "rkjs": teacherId,
          "evaluate": comment,
          "evaluateDetail":
              '[{"question_id":"248","score":"9.00","item_index":"1"},{"question_id":"249","score":"11.00","item_index":"1"},{"question_id":"250","score":"9.00","item_index":"1"},{"question_id":"251","score":"11.00","item_index":"1"},{"question_id":"252","score":"9.00","item_index":"1"},{"question_id":"253","score":"11.00","item_index":"1"},{"question_id":"254","score":"9.00","item_index":"1"},{"question_id":"255","score":"11.00","item_index":"1"},{"question_id":"256","score":"11.00","item_index":"1"},{"question_id":"257","score":"9.00","item_index":"1"}]',
          "__RequestVerificationToken": _csrf,
        },
      );
      return res.data == 'ok' || res.data == '无需重复评教';
    } catch (e) {
      return false;
    }
  }

  /// 显示批量评价对话框
  void _showBatchEvaluateDialog() {
    if (data.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("当前没有需要评价的课程")));
      return;
    }

    final TextEditingController commentController = TextEditingController(
      text: "老师授课认真，内容丰富，收获很大！",
    );

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("一键评教"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "将对当前列表中的 ${data.length} 门课程进行统一评价，分数为满分。",
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: commentController,
                decoration: const InputDecoration(
                  labelText: "评价内容",
                  border: OutlineInputBorder(),
                  hintText: "┌( ´_ゝ` )┐",
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text("取消"),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                _startBatchEvaluation(commentController.text);
                commentController.dispose();
              },
              child: const Text("开始评教"),
            ),
          ],
        );
      },
    );
  }

  /// 执行批量评价
  void _startBatchEvaluation(String comment) {
    int successCount = 0;
    int count = 0;
    final ValueNotifier<double> _progressNotifier = ValueNotifier(0.0);
    for (var item in data) {
      evaluate(
        item.courseCode!,
        item.classSectionCode!,
        item.teacherId!,
        comment,
      ).then((success) {
        if (success) successCount++;
        count++;
        _progressNotifier.value = count / data.length;
      });
    }
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return ValueListenableBuilder(
          valueListenable: _progressNotifier,
          builder: (context, value, child) {
            if (value == 1.0) {
              return AlertDialog(
                title: const Text("评教完成"),
                content: Text("成功评价 $successCount / ${data.length} 门课程"),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("确定"),
                  ),
                ],
              );
            }
            return Center(
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        value: value,
                        strokeCap: StrokeCap.round,
                      ),
                      SizedBox(height: 16),
                      Text(
                        "正在批量提交中...${(value * 100).toStringAsFixed(0)}/100%",
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ).then((e) {
      _progressNotifier.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('教学评价'),
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () {
            Scaffold.of(context).openDrawer();
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        elevation: 0,
        onPressed: _showBatchEvaluateDialog,
        icon: const Icon(Icons.auto_awesome),
        label: const Text("一键评教"),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await refresh();
        },
        child: buildState(
          data.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text("暂无待教评课程"),
                      TextButton(
                        onPressed: () => refresh(),
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 64),
                  itemCount: data.length,

                  itemBuilder: (context, index) {
                    return _EvaluationCard(item: data[index]);
                  },
                ),
        ),
      ),
    );
  }
}

class _EvaluationCard extends StatelessWidget {
  const _EvaluationCard({required this.item});

  final CourseInfo item;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      color: colorScheme.primary.withAlpha(5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.courseName ?? "未知课程",
                    style: textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                SizedBox(width: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.courseTypeName ?? "未知",
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${item.academicYear ?? "未知"}学年${item.semester == 1 ? "秋" : "春"} ',
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.person_outline,
                  size: 16,
                  color: colorScheme.outline,
                ),
                const SizedBox(width: 4),
                Text(
                  item.teacherName ?? "未知教师",
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 16),
                Icon(
                  Icons.apartment_outlined,
                  size: 16,
                  color: colorScheme.outline,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    item.teacherDepartmentName ?? "",
                    style: textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '${item.courseCode}-${item.classSectionCode}',
                  textAlign: TextAlign.right,
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant.withAlpha(150),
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

class CourseInfo {
  final String? academicYear; //2025-2026
  final int? semester; //1
  final String? courseCode; //17031003
  final String? courseName; //马克思主义基本原理概论
  final String? teacherId; //001864
  final String? classSectionCode; //09
  final String? courseTypeName; //通修
  final String? teacherName; //周亚萍
  final String? teacherDepartmentName;
  final String? teacherDepartmentCode; //5003

  CourseInfo({
    this.academicYear,
    this.semester,
    this.courseCode,
    this.courseName,
    this.teacherId,
    this.classSectionCode,
    this.courseTypeName,
    this.teacherName,
    this.teacherDepartmentName,
    this.teacherDepartmentCode,
  });

  factory CourseInfo.fromJson(Map<String, dynamic> json) {
    return CourseInfo(
      academicYear: json['xn'] as String?,
      semester: json['xq'] as int?,
      courseCode: json['kcdm'] as String?,
      courseName: json['kcmc'] as String?,
      teacherId: json['rkjs'] as String?,
      classSectionCode: json['kxh'] as String?,
      courseTypeName: json['kclxmc'] as String?,
      teacherName: json['teacher_xm'] as String?,
      teacherDepartmentName: json['teacher_dwmc'] as String?,
      teacherDepartmentCode: json['teacher_dwdm'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'xn': academicYear,
      'xq': semester,
      'kcdm': courseCode,
      'kcmc': courseName,
      'rkjs': teacherId,
      'kxh': classSectionCode,
      'kclxmc': courseTypeName,
      'teacher_xm': teacherName,
      'teacher_dwmc': teacherDepartmentName,
      'teacher_dwdm': teacherDepartmentCode,
    };
  }
}
