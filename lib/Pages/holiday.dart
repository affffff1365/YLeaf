import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:yleaf/HttpClient/http_client.dart';
import '../SharedPerfs/user_info.dart';
import 'package:yleaf/Widgets/PageState.dart';

class HolidayPage extends StatefulWidget {
  const HolidayPage({super.key});

  @override
  State<HolidayPage> createState() => _HolidayPageState();
}

class _HolidayPageState extends State<HolidayPage> {
  int selectedIndex = 1;

  // 保存 NotificationPage 的 Key 以便调用刷新
  final GlobalKey<_HolidayRegistrationPageState> _registrationKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    try {
      // 2. 刷新两个页面的数据
      await Future.wait([
        refreshRecordData(),
        // 如果当前在登记页，也刷新登记页的数据
        if (_registrationKey.currentState != null)
          _registrationKey.currentState!.loadSetting(),
      ]);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("数据加载失败: $e"),
            action: SnackBarAction(label: "重试", onPressed: _initData),
          ),
        );
      }
    }
  }

  // 下拉刷新逻辑
  Future<void> _onRefresh() async {
    if (selectedIndex == 0) {
      // 刷新登记页
      if (_registrationKey.currentState != null) {
        await _registrationKey.currentState!.loadSetting();
      }
    } else {
      // 刷新历史记录
      await refreshRecordData();
    }
  }

  Future<void> refreshRecordData() async {}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('假期登记'),
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () {
            Scaffold.of(context).openDrawer();
          },
        ),
      ),

      body: false
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _onRefresh,
              child: IndexedStack(
                // 使用 IndexedStack 保持页面状态
                index: selectedIndex,
                children: [
                  // 1. 假期登记页 (重构为有状态组件)
                  // HolidayRegistrationPage(key: _registrationKey),
                  Text('data'),
                  // 2. 登记历史页
                  HoildayRecordPage(),
                ],
              ),
            ),
      bottomNavigationBar: NavigationBar(
        onDestinationSelected: (value) {
          setState(() {
            selectedIndex = value;
          });
        },
        selectedIndex: selectedIndex,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            label: '假期登记',
            selectedIcon: Icon(Icons.assignment),
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            label: '登记历史',
            selectedIcon: Icon(Icons.history),
          ),
        ],
      ),
    );
  }
}

class HolidayRegistrationPage extends StatefulWidget {
  const HolidayRegistrationPage({super.key});

  @override
  State<HolidayRegistrationPage> createState() =>
      _HolidayRegistrationPageState();
}

class _HolidayRegistrationPageState extends State<HolidayRegistrationPage> {
  bool _isLoading = false;
  HolidaySettingInfo? _settingInfo;
  bool _hasTask = false;

  final _formKey = GlobalKey<FormState>();

  // 基础信息
  late TextEditingController _startDateController;
  late TextEditingController _endDateController;

  // 去向
  String? _leaveOrStayId; // 1:离校, 2:留校
  String? _destinationTypeId; // 具体的去向类型ID

  // 离校独有
  String? _provinceId;
  String? _cityId;
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _reasonController = TextEditingController();

  // 返校信息
  late TextEditingController _returnDateController;
  late TextEditingController _contactPhoneController;
  late TextEditingController _contactNameController;
  String? _relationId;
  final TextEditingController _remarkController = TextEditingController();

  // 动态数据
  List<Map<String, String>> _cityList = [];

  @override
  void initState() {
    super.initState();
    _startDateController = TextEditingController();
    _endDateController = TextEditingController();
    _returnDateController = TextEditingController();
    _contactPhoneController = TextEditingController();
    _contactNameController = TextEditingController();
    loadSetting();
  }

  @override
  void dispose() {
    _startDateController.dispose();
    _endDateController.dispose();
    _addressController.dispose();
    _reasonController.dispose();
    _returnDateController.dispose();
    _contactPhoneController.dispose();
    _contactNameController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  Future<void> loadSetting() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final dio = Client.instance.dio;
      final res = await dio.post(
        "https://xg.yzu.edu.cn/xsfw/sys/swmjjrlfxapp/modules/MobileReturnSchool/queryHolidaySetting.do",
        data: {'data': "{}"},
      );

      final data = res.data['data'];
      final hasSetting = data['HASSETTING'] == true;

      if (hasSetting) {
        final info = HolidaySettingInfo.fromJson(data['SETTINGINFO']);
        if (info.registrationId == null || info.registrationId!.isEmpty) {
          _settingInfo = info;
          _hasTask = true;
          _prefillForm(info);
        } else {
          _hasTask = false;
        }
      } else {
        _hasTask = false;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("配置加载失败: $e")));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _prefillForm(HolidaySettingInfo info) {
    _startDateController.text = info.startDate ?? "";
    _endDateController.text = info.endDate ?? "";
    _returnDateController.text =
        (info.endDate != null && info.endDate!.isNotEmpty) ? info.endDate! : "";
    _tryAutoFillLocalData();
  }

  Future<void> _tryAutoFillLocalData() async {
    final user = User.instance ?? await User.getInstance();
    final defaults = user.holidayDefaults;

    if (defaults.isEmpty) return;

    setState(() {
      bool filled = false;

      // 1. 填充去向类型 (离校/留校)
      if (defaults.containsKey('leaveOrStayId')) {
        _leaveOrStayId = defaults['leaveOrStayId'];
        filled = true;
      }

      // 2. 填充具体的去向类型 (如回家)
      if (defaults.containsKey('destinationTypeId')) {
        _destinationTypeId = defaults['destinationTypeId'];
        filled = true;
      }

      // 3. 填充省市 (仅当离校时)
      if (_leaveOrStayId == '1') {
        if (defaults.containsKey('provinceId')) {
          _provinceId = defaults['provinceId'];
          // 必须手动触发城市加载，否则城市列表是空的，ID 也对不上
          if (_provinceId != null) {
            _fetchCities(_provinceId!);
          }
          filled = true;
        }
        if (defaults.containsKey('cityId')) {
          // 确保城市ID在当前列表里 (虽然 _fetchCities 是同步的，但安全起见)
          _cityId = defaults['cityId'];
          filled = true;
        }
        if (defaults.containsKey('address')) {
          _addressController.text = defaults['address']!;
          filled = true;
        }
      }

      // 4. 填充说明/原因
      if (defaults.containsKey('reason')) {
        _reasonController.text = defaults['reason']!;
        filled = true;
      }

      // 5. 填充联系人信息 (如果输入框当前为空才填充，防止覆盖 API 返回的)
      if (_contactNameController.text.isEmpty &&
          defaults.containsKey('contactName')) {
        _contactNameController.text = defaults['contactName']!;
        filled = true;
      }
      if (_contactPhoneController.text.isEmpty &&
          defaults.containsKey('contactPhone')) {
        _contactPhoneController.text = defaults['contactPhone']!;
        filled = true;
      }
      if (_relationId == null && defaults.containsKey('relationId')) {
        _relationId = defaults['relationId'];
        filled = true;
      }

      // 6. 备注
      if (_remarkController.text.isEmpty && defaults.containsKey('remark')) {
        _remarkController.text = defaults['remark']!;
      }

      if (filled && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text("已自动填充上次使用的信息")));
      }
    });
  }

  void _fetchCities(String provinceId) {
    final cities = CityData.getCitiesByProvinceId(provinceId);
    setState(() {
      _cityList = cities;
      _cityId = null;
      // 兜底逻辑：如果该省份数据我没写进去，给个默认值防止UI空白
      if (_cityList.isEmpty) {
        _cityList = [
          {"id": "${provinceId.substring(0, 2)}0100", "name": "其他城市"},
        ];
      }
    });
  }

  Future<void> _selectDate(TextEditingController controller) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() {
        controller.text =
            "${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}";
      });
    }
  }

  // 辅助方法：从字典列表里根据ID获取名字
  String _getNameById(List<Map<String, String>> dict, String? id) {
    if (id == null) return "";
    final item = dict.firstWhere(
      (e) => e['id'] == id,
      orElse: () => {"name": ""},
    );
    return item['name'] ?? "";
  }

  String _getCityNameById(String? id) {
    if (id == null) return "";
    final item = _cityList.firstWhere(
      (e) => e['id'] == id,
      orElse: () => {"name": ""},
    );
    return item['name'] ?? "";
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_leaveOrStayId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("请选择去向类型")));
      return;
    }

    final dio = Client.instance.dio;
    final isLeave = _leaveOrStayId == "1";

    // 1. 构造 fxData：保留原始所有字段，覆盖用户填写的
    Map<String, dynamic> fxData = Map.from(_settingInfo?.rawJson ?? {});

    fxData["JJRKSRQ"] = _startDateController.text;
    fxData["JJRJSRQ"] = _endDateController.text;
    fxData["JJLXR"] = _contactNameController.text;
    fxData["JJLXRDH"] = _contactPhoneController.text;
    fxData["BZ"] = _remarkController.text;
    fxData["YJFXRQ"] = _returnDateController.text;
    fxData["TJJLXRGX"] = _relationId ?? "";
    fxData["TJJLXRGX_DISPLAY"] = _getNameById(
      HolidayDicts.relations,
      _relationId,
    );
    fxData["SFYDCNS"] = "0";

    // 确保不传 null
    fxData.forEach((key, value) {
      if (value == null) fxData[key] = "";
    });

    // 2. 构造 qxData
    Map<String, dynamic> qxItem = {
      "JJRQXLX": _leaveOrStayId ?? "",
      "JJRQXLX_DISPLAY": _getNameById(HolidayDicts.leaveOrStay, _leaveOrStayId),
      "KSRQ": _startDateController.text,
      "JSRQ": _endDateController.text,
      "JJRQX": _destinationTypeId ?? "",
      "JJRQX_DISPLAY": isLeave
          ? _getNameById(HolidayDicts.leaveTypes, _destinationTypeId)
          : _getNameById(HolidayDicts.stayTypes, _destinationTypeId),

      // 离校字段
      "XXDZ": isLeave ? _addressController.text : "",
      "QXSM": isLeave ? _reasonController.text : "",
      "BY1": isLeave ? (_provinceId ?? "") : "",
      "BY1_DISPLAY": isLeave
          ? _getNameById(HolidayDicts.provinces, _provinceId)
          : "",
      "BY2": isLeave ? (_cityId ?? "") : "",
      "BY2_DISPLAY": isLeave ? _getCityNameById(_cityId) : "",
      "BY3": "", "BY3_DISPLAY": "", "LXYY": "", // 离校时留校原因为空
    };

    // 留校时特殊处理
    if (!isLeave) {
      qxItem["LXYY"] = _reasonController.text; // 留校原因
    }

    final postData = {
      "fxData": fxData,
      "qxData": [qxItem],
    };

    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (c) => const Center(child: CircularProgressIndicator()),
      );

      final res = await dio.post(
        "https://xg.yzu.edu.cn/xsfw/sys/swmjjrlfxapp/modules/MobileReturnSchool/saveHolidayApply.do",
        data: {'data': jsonEncode(postData)},
      );

      if (mounted) {
        _saveLocalData();
        Navigator.pop(context);
        if (res.data['code'] == "0") {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text("提交成功")));
          loadSetting();
        } else {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text("提交失败: ${res.data['msg']}")));
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("请求错误: $e")));
      }
    }
  }

  Future<void> _saveLocalData() async {
    final user = User.instance ?? await User.getInstance();

    final Map<String, String> dataToSave = {
      if (_leaveOrStayId != null) 'leaveOrStayId': _leaveOrStayId!,
      if (_destinationTypeId != null) 'destinationTypeId': _destinationTypeId!,
      if (_provinceId != null) 'provinceId': _provinceId!,
      if (_cityId != null) 'cityId': _cityId!,
      if (_addressController.text.isNotEmpty)
        'address': _addressController.text,
      if (_reasonController.text.isNotEmpty) 'reason': _reasonController.text,
      if (_contactNameController.text.isNotEmpty)
        'contactName': _contactNameController.text,
      if (_contactPhoneController.text.isNotEmpty)
        'contactPhone': _contactPhoneController.text,
      if (_relationId != null) 'relationId': _relationId!,
      if (_remarkController.text.isNotEmpty) 'remark': _remarkController.text,
    };

    user.holidayDefaults = dataToSave;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && !_hasTask)
      return const Center(child: CircularProgressIndicator());
    if (!_hasTask || _settingInfo == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.3),
          const Center(child: Text("暂无需要登记的假期")),
        ],
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      physics: const AlwaysScrollableScrollPhysics(),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.edit_calendar),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _settingInfo!.holidayName ?? "假期登记",
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: Theme.of(
                            context,
                          ).colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 1. 假期去向
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surfaceContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionTitle(title: "假期去向"),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _startDateController,
                            readOnly: true,
                            decoration: const InputDecoration(
                              labelText: "开始日期",
                              border: OutlineInputBorder(),
                            ),
                            onTap: () => _selectDate(_startDateController),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _endDateController,
                            readOnly: true,
                            decoration: const InputDecoration(
                              labelText: "结束日期",
                              border: OutlineInputBorder(),
                            ),
                            onTap: () => _selectDate(_endDateController),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: "去向类型",
                        border: OutlineInputBorder(),
                      ),
                      initialValue: _leaveOrStayId,
                      items: HolidayDicts.leaveOrStay
                          .map(
                            (e) => DropdownMenuItem(
                              value: e['id'],
                              child: Text(e['name']!),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() {
                        _leaveOrStayId = v;
                        _provinceId = null;
                        _cityId = null;
                        _destinationTypeId = null;
                      }),
                    ),

                    if (_leaveOrStayId == "1") ...[
                      // 离校
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _destinationTypeId,
                        isExpanded: true, // 修复溢出
                        decoration: const InputDecoration(
                          labelText: "离校去向",
                          border: OutlineInputBorder(),
                        ),
                        items: HolidayDicts.leaveTypes
                            .map(
                              (e) => DropdownMenuItem(
                                value: e['id'],
                                child: Text(e['name']!),
                              ),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _destinationTypeId = v),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _provinceId,
                              isExpanded: true, // 修复溢出
                              decoration: const InputDecoration(
                                labelText: "省份",
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 16,
                                ),
                              ),
                              items: HolidayDicts.provinces
                                  .map(
                                    (e) => DropdownMenuItem(
                                      value: e['id'],
                                      child: Text(
                                        e['name']!,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                setState(() {
                                  _provinceId = v;
                                  _cityList = [];
                                  _cityId = null;
                                });
                                if (v != null) _fetchCities(v);
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _cityId,
                              isExpanded: true, // 修复溢出
                              decoration: const InputDecoration(
                                labelText: "城市",
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 16,
                                ),
                              ),
                              items: _cityList
                                  .map(
                                    (e) => DropdownMenuItem(
                                      value: e['id'],
                                      child: Text(
                                        e['name']!,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) => setState(() => _cityId = v),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _addressController,
                        decoration: const InputDecoration(
                          labelText: "详细地址",
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _reasonController,
                        decoration: const InputDecoration(
                          labelText: "去向说明",
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ] else if (_leaveOrStayId == "2") ...[
                      // 留校
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _destinationTypeId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: "留校类型",
                          border: OutlineInputBorder(),
                        ),
                        items: HolidayDicts.stayTypes
                            .map(
                              (e) => DropdownMenuItem(
                                value: e['id'],
                                child: Text(e['name']!),
                              ),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _destinationTypeId = v),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _reasonController,
                        decoration: const InputDecoration(
                          labelText: "留校原因",
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 2. 返校信息 (UI代码保持一致，篇幅省略，核心逻辑已在上面更新)
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.surfaceContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionTitle(title: "返校信息"),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _returnDateController,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: "预计返校日期",
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.event_available),
                      ),
                      onTap: () => _selectDate(_returnDateController),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      initialValue: _settingInfo?.studentPhone,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: "本人手机号",
                        border: OutlineInputBorder(),
                        filled: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _contactNameController,
                            decoration: const InputDecoration(
                              labelText: "紧急联系人",
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _relationId,
                            decoration: const InputDecoration(
                              labelText: "关系",
                              border: OutlineInputBorder(),
                            ),
                            items: HolidayDicts.relations
                                .map(
                                  (e) => DropdownMenuItem(
                                    value: e['id'],
                                    child: Text(e['name']!),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => setState(() => _relationId = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _contactPhoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: "紧急联系人电话",
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _remarkController,
                      decoration: const InputDecoration(
                        labelText: "备注",
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _submit,
                child: const Text("提交申请"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HolidaySettingInfo {
  final String? startDate; // JJRKSRQ
  final String? endDate; // JJRJSRQ
  final String? studentPhone; // SJH
  final String? year; // XN
  final String? holidayCode; // JJRDM
  final String? holidayName; // JJRMC
  final String? registrationId; // DJBH (如果存在，说明已登记过)
  final String? serverDate; // DQRQ
  final Map<String, dynamic> rawJson;

  HolidaySettingInfo({
    this.startDate,
    this.endDate,
    this.studentPhone,
    this.year,
    this.holidayCode,
    this.holidayName,
    this.registrationId,
    this.serverDate,
    this.rawJson = const {},
  });

  factory HolidaySettingInfo.fromJson(Map<String, dynamic> json) {
    return HolidaySettingInfo(
      startDate: json['JJRKSRQ'],
      endDate: json['JJRJSRQ'],
      studentPhone: json['SJH'],
      year: json['XN'],
      holidayCode: json['JJRDM'],
      holidayName: json['JJRMC'],
      registrationId: json['DJBH'],
      serverDate: json['DQRQ'],
      rawJson: json,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class HoildayRecordPage extends StatefulWidget {
  @override
  State<HoildayRecordPage> createState() => _HoildayRecordPageState();
}

class _HoildayRecordPageState extends State<HoildayRecordPage> with StateMixin {
  // 数据源
  static List<HolidayRecord>? recordList;
  @override
  void initState() {
    super.initState();
    _getPermissionAndRefresh();
  }

  Future<void> _getPermissionAndRefresh() async {
    final dio = Client.instance.dio;

    try {
      // 请求权限相关接口 (防止403)
      // 这些通常只需要请求一次，但放在这里也没问题
      await dio.post(
        "https://xg.yzu.edu.cn/xsfw/sys/swpubapp/NewMobileAPIController/getUserRoles.do",
        data: {'data': '{"APPID":"5141868395557297"}'},
      );
      await dio.post(
        "https://xg.yzu.edu.cn/xsfw/sys/swpubapp/NewMobileAPIController/setAppRole.do",
        data: {
          'data':
              '{"APPID":"5141868395557297","APPNAME":"swmjjrlfxapp","ROLEID":"37867fe8e13a4b85814f8eb02a5fedf1"}',
        },
      );
      //第一次刷新
      refresh(cache: true);
    } on Exception catch (e, s) {
      if (mounted)
        setState(() {
          exception = e;
          stackTrace = s;
        });
    }
  }

  @override
  void refresh({bool cache = false}) async {
    //刷新假期历史记录,带有缓存
    super.refresh();
    try {
      if (!cache || recordList == null) {
        final dio = Client.instance.dio;
        final recordRes = await dio.post(
          "https://xg.yzu.edu.cn/xsfw/sys/swmjjrlfxapp/modules/MobileReturnSchool/queryStudentRecord.do",
          data: {'data': "{}"},
        );

        final list = recordRes.data['data'] as List;
        recordList = list.map((e) => HolidayRecord.fromJson(e)).toList();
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

  @override
  Widget build(BuildContext context) {
    return buildState(
      recordList == null || recordList!.isEmpty
          ?
            // 必须包裹在 ListView 中，否则 RefreshIndicator 不起作用
            ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(height: MediaQuery.of(context).size.height * 0.3),
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.history_toggle_off,
                        size: 64,
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                      const SizedBox(height: 16),
                      const Text("当前暂无登记假期的记录"),
                    ],
                  ),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: recordList!.length,
              separatorBuilder: (context, index) => Divider(
                indent: 20,
                endIndent: 20,
                color: Theme.of(
                  context,
                ).colorScheme.outlineVariant.withAlpha(120),
                height: 1,
              ),
              itemBuilder: (context, index) {
                final item = recordList![index];
                return HoildayRecordItem(item);
              },
            ),
    );
  }
}

class HoildayRecordItem extends StatelessWidget {
  const HoildayRecordItem(this.item, {super.key});
  final HolidayRecord item;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        try {
          // 修改为单例调用
          final dio = Client.instance.dio;

          // 显示加载中
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (c) => const Center(child: CircularProgressIndicator()),
          );

          final res = await dio.post(
            'https://xg.yzu.edu.cn/xsfw/sys/swmjjrlfxapp/modules/MobileReturnSchool/queryApplyInfo.do',
            data: {'data': '{"WID":"${item.id}"}'},
          );

          if (context.mounted) Navigator.pop(context); // 关闭 loading

          final data = HolidayDetailData.fromJson(res.data["data"]);

          if (context.mounted) {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => HolidayDetailPage(data: data),
              ),
            );
          }
        } catch (e) {
          if (context.mounted) {
            Navigator.pop(context); // 关闭 loading
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text("获取详情失败: $e")));
          }
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 第一行：节日名称 + 审核状态
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  item.holidayName.toString(),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.auditStatusDisplay.toString(),
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 第二行：请假时间范围
            Row(
              children: [
                Icon(
                  Icons.date_range,
                  size: 16,
                  color: Theme.of(context).colorScheme.outline,
                ),
                const SizedBox(width: 8),
                Text(
                  "${item.startDate} 至 ${item.endDate}",
                  style: Theme.of(context).textTheme.labelLarge!.copyWith(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 第三行：返校状态 + 预计/实际时间
            Row(
              children: [
                Icon(
                  Icons.school,
                  size: 16,
                  color: Theme.of(context).colorScheme.outline,
                ),
                const SizedBox(width: 8),
                Text(
                  "返校状态: ${item.returnStatusDisplay}",
                  style: Theme.of(context).textTheme.labelLarge!.copyWith(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
                const Spacer(),
                if (item.actualReturnDate != null)
                  Text(
                    "返校日: ${item.actualReturnDate}", // FXRQ
                    style: Theme.of(context).textTheme.labelLarge!.copyWith(
                      color: Theme.of(context).colorScheme.outlineVariant,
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

class HolidayDetailPage extends StatelessWidget {
  const HolidayDetailPage({super.key, required this.data});
  final HolidayDetailData data;

  @override
  Widget build(BuildContext context) {
    final info = data.applyInfo;
    final details = data.details ?? [];
    final auditNodes = data.auditProcess ?? [];
    final colorScheme = Theme.of(context).colorScheme;
    // 如果没有核心信息，显示空状态
    if (info == null) {
      return Scaffold(
        appBar: AppBar(title: const Text("申请详情")),
        body: const Center(child: Text("暂无详情信息")),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text("申请详情")),
      // 使用 Theme 的背景色，通常是浅灰色或白色
      floatingActionButton: FloatingActionButton.extended(
        label: Text('返校签到'),
        icon: Icon(Icons.pin_drop),
        onPressed: () async {
          final dio = Client.instance.dio;
          final user = await User.getInstance();
          final res = await dio.post(
            'https://xg.yzu.edu.cn/xsfw/sys/swmjjrlfxapp/modules/MobileReturnSchool/setFXQK.do',
            data: {
              'data': jsonEncode({
                "XSBH": user.uid,
                "DJXN": "",
                "DJRQ": "",
                "JJRDM": info.holidayCode,
                "FXQK": "",
                "YL2": "",
                "YL1": "",
              }),
            },
          );
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(res.data['msg'])));
        },
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // 1. 顶部基本状态卡片
          _HeaderCard(info: info),
          const SizedBox(height: 16),
          // 2. 详细行程卡片
          Card(
            elevation: 0,
            color: colorScheme.surfaceContainer, // 使用 surfaceContainer
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionTitle(title: "详细信息"), // 标题移入卡片内部
                  const SizedBox(height: 12),
                  if (details.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          "无详细行程",
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  else
                    // _DetailCard 本身也是 Card, 形成嵌套, 视觉效果很好
                    Column(
                      children: details
                          .map((item) => _DetailCard(item: item))
                          .toList(),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16), // 卡片之间的间距
          // 3. 审核流程卡片
          Card(
            elevation: 0,
            color: colorScheme.surfaceContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 20.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionTitle(title: "审核流程"),
                  const SizedBox(height: 12),
                  if (auditNodes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          "暂无审核流程",
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  else
                    // _AuditList 本身是 Card, 为避免 Card 嵌套, 建议将其内部的 Card 移除
                    _AuditList(nodes: auditNodes),
                ],
              ),
            ),
          ),

          // 底部留白，防止被 FAB 挡住
          const SizedBox(height: 96),
        ],
      ),
    );
  }
}

/// 顶部核心信息卡片
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.info});
  final ApplyInfo info;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    // 状态颜色逻辑：通过为绿色，其他为 Primary 或 Error
    final bool isPassed = info.auditStatusDisplay == '已通过';
    final Color statusColor = isPassed ? Colors.green : colorScheme.primary;

    return Card(
      elevation: 0, // M3 风格通常由颜色区分层级
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    info.holidayName ?? "未知假期",
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    info.auditStatusDisplay ?? "未知",
                    style: textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1),
            ),
            _InfoRow(
              icon: Icons.person_outline,
              label: "申请人",
              value: info.studentId,
            ),
            _InfoRow(
              icon: Icons.phone_outlined,
              label: "联系电话",
              value: info.studentPhone,
            ),
            _InfoRow(
              icon: Icons.contact_phone_outlined,
              label: "紧急联系",
              value: "${info.contactName} (${info.relationshipDisplay})",
            ),
            _InfoRow(
              icon: Icons.calendar_today_outlined,
              label: "申请时间",
              value: info.applyDate,
            ),
          ],
        ),
      ),
    );
  }
}

/// 审核流程列表
class _AuditList extends StatelessWidget {
  const _AuditList({required this.nodes});
  final List<AuditNode> nodes;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: nodes.length,
      separatorBuilder: (c, i) => Divider(
        height: 1,
        indent: 56,
        endIndent: 16,
        color: colorScheme.outlineVariant.withValues(alpha: 0.5),
      ),
      itemBuilder: (context, index) {
        final node = nodes[index];
        final hasLog = node.logs != null && node.logs!.isNotEmpty;
        final AuditLog? log = hasLog ? node.logs!.first : null;

        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 0, // 列表项与父级卡片边距对齐
            vertical: 8,
          ),
          leading: CircleAvatar(
            radius: 20,
            backgroundColor: hasLog
                ? Colors.green.withValues(alpha: 0.1)
                : colorScheme.surfaceContainerHighest,
            child: Icon(
              hasLog
                  ? Icons.check_circle_outline
                  : Icons.hourglass_empty_outlined,
              color: hasLog ? Colors.green : colorScheme.onSurfaceVariant,
              size: 20,
            ),
          ),
          title: Text(
            node.nodeName ?? "节点",
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          subtitle: hasLog
              ? Padding(
                  padding: const EdgeInsets.only(top: 4.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: "${log?.approverName ?? '-'} ",
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            TextSpan(text: log?.opinion ?? '-'),
                          ],
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        log?.auditTime ?? '',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colorScheme.outline,
                        ),
                      ),
                    ],
                  ),
                )
              : Text(
                  "待处理",
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colorScheme.outline),
                ),
        );
      },
    );
  }
}

/// 详细行程单项卡片
class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.item});
  final DetailItem item;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.typeDisplay ?? "类型未知",
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSecondaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.destinationType ?? "",
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _InfoRow(
              icon: Icons.date_range,
              label: "时间",
              value: "${item.startDate} 至 ${item.endDate}",
              compact: true,
            ),
            _InfoRow(
              icon: Icons.edit_note,
              label: "事由",
              value: item.reason,
              compact: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// 通用的小组件：图标 + 标签 + 值的行
class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final String? value;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final displayValue = value ?? "-";

    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 2 : 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: compact ? 16 : 18, color: colorScheme.outline),
          const SizedBox(width: 12),
          Text(
            "$label: ",
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          Expanded(
            child: Text(
              displayValue,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: compact ? FontWeight.normal : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

//---------------------以下为数据模型--------------------
class HolidayRecord {
  final String? id;

  final String? studentId;

  final String? studentPhone;

  final String? holidayName;

  final String? holidayCode;

  final String? holidayNameDisplay;

  final String? holidayType;

  final String? registrationId;

  final String? academicYear;

  final String? academicYearDisplay;

  final String? applicationDate;

  final String? startDate;

  final String? endDate;

  final String? auditStatus;

  final String? auditStatusDisplay;

  final String? isRejected;

  final String? isActiveFlag;

  final String? isActiveDisplay;

  final String? contactName;

  final String? contactPhone;

  final String? contactRelationCode;

  final String? contactRelationDisplay;

  final String? returnStatusCode;

  final String? returnStatusDisplay;

  final String? actualReturnDate;

  final String? estimatedReturnDate;

  final String? returnDelayReason;

  final String? serverDate;

  final String? remark;

  // Unmapped fields or generic fields kept just in case
  final String? year; // XN
  final String? yearDisplay; // XN_DISPLAY
  final String? leaveReasonCodeDisplay; // LXYYDM_DISPLAY

  HolidayRecord({
    this.id,
    this.studentId,
    this.studentPhone,
    this.holidayName,
    this.holidayCode,
    this.holidayNameDisplay,
    this.holidayType,
    this.registrationId,
    this.academicYear,
    this.academicYearDisplay,
    this.applicationDate,
    this.startDate,
    this.endDate,
    this.auditStatus,
    this.auditStatusDisplay,
    this.isRejected,
    this.isActiveFlag,
    this.isActiveDisplay,
    this.contactName,
    this.contactPhone,
    this.contactRelationCode,
    this.contactRelationDisplay,
    this.returnStatusCode,
    this.returnStatusDisplay,
    this.actualReturnDate,
    this.estimatedReturnDate,
    this.returnDelayReason,
    this.serverDate,
    this.remark,
    this.year,
    this.yearDisplay,
    this.leaveReasonCodeDisplay,
  });

  factory HolidayRecord.fromJson(Map<String, dynamic> json) {
    return HolidayRecord(
      id: json['WID'] as String?,
      studentId: json['XSBH'] as String?,
      studentPhone: json['SJH'] as String?,
      holidayName: json['JJRMC'] as String?,
      holidayCode: json['JJRDM'] as String?,
      holidayNameDisplay: json['JJRDM_DISPLAY'] as String?,
      holidayType: json['JJRQXLX'] as String?,
      registrationId: json['DJBH'] as String?,
      academicYear: json['DJXN'] as String?,
      academicYearDisplay: json['DJXN_DISPLAY'] as String?,
      applicationDate: json['DJRQ'] as String?,
      startDate: json['DJKSRQ'] as String?,
      endDate: json['DJJSRQ'] as String?,
      auditStatus: json['SHZT'] as String?,
      auditStatusDisplay: json['SHZT_DISPLAY'] as String?,
      isRejected: json['SFTH'] as String?,
      isActiveFlag: json['SFSY'] as String?,
      isActiveDisplay: json['SFSY_DISPLAY'] as String?,
      contactName: json['JJLXR'] as String?,
      contactPhone: json['JJLXRDH'] as String?,
      contactRelationCode: json['TJJLXRGX'] as String?,
      contactRelationDisplay: json['TJJLXRGX_DISPLAY'] as String?,
      returnStatusCode: json['FXQK'] as String?,
      returnStatusDisplay: json['FXQK_DISPLAY'] as String?,
      actualReturnDate: json['FXRQ'] as String?,
      estimatedReturnDate: json['YJFXRQ'] as String?,
      returnDelayReason: json['FXYQYY_DISPLAY'] as String?,
      serverDate: json['DQRQ'] as String?,
      remark: json['BZ'] as String?,
      year: json['XN'] as String?,
      yearDisplay: json['XN_DISPLAY'] as String?,
      leaveReasonCodeDisplay: json['LXYYDM_DISPLAY'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'WID': id,
      'XSBH': studentId,
      'SJH': studentPhone,
      'JJRMC': holidayName,
      'JJRDM': holidayCode,
      'JJRDM_DISPLAY': holidayNameDisplay,
      'JJRQXLX': holidayType,
      'DJBH': registrationId,
      'DJXN': academicYear,
      'DJXN_DISPLAY': academicYearDisplay,
      'DJRQ': applicationDate,
      'DJKSRQ': startDate,
      'DJJSRQ': endDate,
      'SHZT': auditStatus,
      'SHZT_DISPLAY': auditStatusDisplay,
      'SFTH': isRejected,
      'SFSY': isActiveFlag,
      'SFSY_DISPLAY': isActiveDisplay,
      'JJLXR': contactName,
      'JJLXRDH': contactPhone,
      'TJJLXRGX': contactRelationCode,
      'TJJLXRGX_DISPLAY': contactRelationDisplay,
      'FXQK': returnStatusCode,
      'FXQK_DISPLAY': returnStatusDisplay,
      'FXRQ': actualReturnDate,
      'YJFXRQ': estimatedReturnDate,
      'FXYQYY_DISPLAY': returnDelayReason,
      'DQRQ': serverDate,
      'BZ': remark,
      'XN': year,
      'XN_DISPLAY': yearDisplay,
      'LXYYDM_DISPLAY': leaveReasonCodeDisplay,
    };
  }
}

class HolidayDetailData {
  /// HASINFO: Flag indicating if info exists
  final bool? hasInfo;

  /// APPLYINFO: Main application details
  final ApplyInfo? applyInfo;

  /// SHXX: Audit/Approval Process Nodes
  final List<AuditNode>? auditProcess;

  /// DETAILINFO: specific leave details
  final List<DetailItem>? details;

  /// SFKCH: Can Withdraw Flag
  final bool? canWithdraw;

  /// SFKDJYF: Can Register Return Flag
  final bool? canRegisterReturn;

  HolidayDetailData({
    this.hasInfo,
    this.applyInfo,
    this.auditProcess,
    this.details,
    this.canWithdraw,
    this.canRegisterReturn,
  });

  factory HolidayDetailData.fromJson(Map<String, dynamic> json) {
    return HolidayDetailData(
      hasInfo: json['HASINFO'] as bool?,
      applyInfo: json['APPLYINFO'] != null
          ? ApplyInfo.fromJson(json['APPLYINFO'])
          : null,
      auditProcess: (json['SHXX'] as List<dynamic>?)
          ?.map((e) => AuditNode.fromJson(e))
          .toList(),
      details: (json['DETAILINFO'] as List<dynamic>?)
          ?.map((e) => DetailItem.fromJson(e))
          .toList(),
      canWithdraw: json['SFKCH'] as bool?,
      canRegisterReturn: json['SFKDJYF'] as bool?,
    );
  }
}

/// Corresponds to APPLYINFO
class ApplyInfo {
  final String? holidayCode;
  final String? id; // WID
  final String? holidayName; // JJRMC
  final String? studentId; // XSBH
  final String? studentPhone; // SJH
  final String? contactName; // JJLXR
  final String? contactPhone; // JJLXRDH
  final String? relationshipDisplay; // TJJLXRGX_DISPLAY
  final String? auditStatusDisplay; // SHZT_DISPLAY
  final String? startDate; // DJKSRQ
  final String? endDate; // DJJSRQ
  final String? academicYear; // DJXN_DISPLAY
  final String? applyDate; // DJRQ

  ApplyInfo({
    this.holidayCode,
    this.id,
    this.holidayName,
    this.studentId,
    this.studentPhone,
    this.contactName,
    this.contactPhone,
    this.relationshipDisplay,
    this.auditStatusDisplay,
    this.startDate,
    this.endDate,
    this.academicYear,
    this.applyDate,
  });

  factory ApplyInfo.fromJson(Map<String, dynamic> json) {
    return ApplyInfo(
      holidayCode: json['JJRDM'],
      id: json['WID'],
      holidayName: json['JJRMC'],
      studentId: json['XSBH'],
      studentPhone: json['SJH'],
      contactName: json['JJLXR'],
      contactPhone: json['JJLXRDH'],
      relationshipDisplay: json['TJJLXRGX_DISPLAY'],
      auditStatusDisplay: json['SHZT_DISPLAY'],
      startDate: json['DJKSRQ'],
      endDate: json['DJJSRQ'],
      academicYear: json['DJXN_DISPLAY'],
      applyDate: json['DJRQ'],
    );
  }
}

/// Corresponds to items in SHXX (Audit Node)
class AuditNode {
  final String? nodeId; // WID
  final String? nodeName; // DQZTDM_DISPLAY (Current Status Name)
  final String? nextNodeName; // XBZTDM_DISPLAY
  final int? order; // PX
  final String? createTime; // CZRQ
  final List<AuditLog>? logs; // SHYJ

  AuditNode({
    this.nodeId,
    this.nodeName,
    this.nextNodeName,
    this.order,
    this.createTime,
    this.logs,
  });

  factory AuditNode.fromJson(Map<String, dynamic> json) {
    return AuditNode(
      nodeId: json['WID'],
      nodeName: json['DQZTDM_DISPLAY'],
      nextNodeName: json['XBZTDM_DISPLAY'],
      order: json['PX'] as int?,
      createTime: json['CZRQ'],
      logs: (json['SHYJ'] as List<dynamic>?)
          ?.map((e) => AuditLog.fromJson(e))
          .toList(),
    );
  }
}

/// Corresponds to items in SHYJ (Specific Approver Action)
class AuditLog {
  final String? approverName; // SHR
  final String? opinion; // SHYJ (e.g. "Agree")
  final String? auditTime; // SHSJ
  final String? statusDisplay; // SHZT_DISPLAY

  AuditLog({
    this.approverName,
    this.opinion,
    this.auditTime,
    this.statusDisplay,
  });

  factory AuditLog.fromJson(Map<String, dynamic> json) {
    return AuditLog(
      approverName: json['SHR'],
      opinion: json['SHYJ'],
      auditTime: json['SHSJ'],
      statusDisplay: json['SHZT_DISPLAY'],
    );
  }
}

/// Corresponds to items in DETAILINFO
class DetailItem {
  final String? typeDisplay; // JJRQXLX_DISPLAY (e.g., Stay at school)
  final String? reason; // LXYY
  final String? startDate; // KSRQ
  final String? endDate; // JSRQ
  final String? destinationType; // JJRQX_DISPLAY

  DetailItem({
    this.typeDisplay,
    this.reason,
    this.startDate,
    this.endDate,
    this.destinationType,
  });

  factory DetailItem.fromJson(Map<String, dynamic> json) {
    return DetailItem(
      typeDisplay: json['JJRQXLX_DISPLAY'],
      reason: json['LXYY'],
      startDate: json['KSRQ'],
      endDate: json['JSRQ'],
      destinationType: json['JJRQX_DISPLAY'],
    );
  }
}

class HolidayDicts {
  static const List<Map<String, String>> leaveOrStay = [
    {"id": "1", "name": "离校"},
    {"id": "2", "name": "留校"},
  ];

  static const List<Map<String, String>> relations = [
    {"id": "1", "name": "父母"},
    {"id": "2", "name": "亲戚"},
    {"id": "3", "name": "同学"},
    {"id": "4", "name": "朋友"},
  ];

  static const List<Map<String, String>> leaveTypes = [
    {"id": "LEAVEQXQT", "name": "其他"},
    {"id": "0C4B2587B0311764E0631885C03A3AD7", "name": "回家"},
    {"id": "0C4B2587B0321764E0631885C03A3AD7", "name": "旅游"},
    {"id": "0C4B3A2E3BEA55EBE0631885C03A7804", "name": "外地探亲"},
    {"id": "0C4B3A2E3BEB55EBE0631885C03A7804", "name": "实习"},
    {"id": "0D4DE601525B6139E0631885C03A2CB5", "name": "求职"},
  ];

  static const List<Map<String, String>> stayTypes = [
    {"id": "STAYQXQT", "name": "其他"},
    {"id": "0C4B3A2E3BEC55EBE0631885C03A7804", "name": "考研考公"},
    {"id": "0C4B3A2E3BED55EBE0631885C03A7804", "name": "科研"},
    {"id": "0C4B2587B0331764E0631885C03A3AD7", "name": "实习实践"},
    {"id": "136563DC12BA3AF9E0631885C03AD9C3", "name": "毕业实验、设计"},
    {"id": "1473F209C6453F70E0631885C03AEBAE", "name": "校外兼职"},
    {"id": "1BAF184C1666299AE0631885C03A2057", "name": "规培"},
  ];

  static const List<Map<String, String>> provinces = [
    {"id": "110000", "name": "北京市"},
    {"id": "120000", "name": "天津市"},
    {"id": "130000", "name": "河北省"},
    {"id": "140000", "name": "山西省"},
    {"id": "150000", "name": "内蒙古自治区"},
    {"id": "210000", "name": "辽宁省"},
    {"id": "220000", "name": "吉林省"},
    {"id": "230000", "name": "黑龙江省"},
    {"id": "310000", "name": "上海市"},
    {"id": "320000", "name": "江苏省"},
    {"id": "330000", "name": "浙江省"},
    {"id": "340000", "name": "安徽省"},
    {"id": "350000", "name": "福建省"},
    {"id": "360000", "name": "江西省"},
    {"id": "370000", "name": "山东省"},
    {"id": "410000", "name": "河南省"},
    {"id": "420000", "name": "湖北省"},
    {"id": "430000", "name": "湖南省"},
    {"id": "440000", "name": "广东省"},
    {"id": "450000", "name": "广西壮族自治区"},
    {"id": "460000", "name": "海南省"},
    {"id": "500000", "name": "重庆市"},
    {"id": "510000", "name": "四川省"},
    {"id": "520000", "name": "贵州省"},
    {"id": "530000", "name": "云南省"},
    {"id": "540000", "name": "西藏自治区"},
    {"id": "610000", "name": "陕西省"},
    {"id": "620000", "name": "甘肃省"},
    {"id": "630000", "name": "青海省"},
    {"id": "640000", "name": "宁夏回族自治区"},
    {"id": "650000", "name": "新疆维吾尔自治区"},
    {"id": "710000", "name": "台湾省"},
    {"id": "810000", "name": "香港特别行政区"},
    {"id": "820000", "name": "澳门特别行政区"},
  ];
}

class CityData {
  /// 根据省份ID获取城市/区列表
  static List<Map<String, String>> getCitiesByProvinceId(String provinceId) {
    return _cityMap[provinceId] ?? [];
  }

  // 数据来源：GB/T 2260 中华人民共和国行政区划代码
  static const Map<String, List<Map<String, String>>> _cityMap = {
    // ================== 华北地区 ==================
    // 北京市 (直辖市 -> 区)
    "110000": [
      {"id": "110101", "name": "东城区"},
      {"id": "110102", "name": "西城区"},
      {"id": "110105", "name": "朝阳区"},
      {"id": "110106", "name": "丰台区"},
      {"id": "110107", "name": "石景山区"},
      {"id": "110108", "name": "海淀区"},
      {"id": "110109", "name": "门头沟区"},
      {"id": "110111", "name": "房山区"},
      {"id": "110112", "name": "通州区"},
      {"id": "110113", "name": "顺义区"},
      {"id": "110114", "name": "昌平区"},
      {"id": "110115", "name": "大兴区"},
      {"id": "110116", "name": "怀柔区"},
      {"id": "110117", "name": "平谷区"},
      {"id": "110118", "name": "密云区"},
      {"id": "110119", "name": "延庆区"},
    ],
    // 天津市 (直辖市 -> 区)
    "120000": [
      {"id": "120101", "name": "和平区"},
      {"id": "120102", "name": "河东区"},
      {"id": "120103", "name": "河西区"},
      {"id": "120104", "name": "南开区"},
      {"id": "120105", "name": "河北区"},
      {"id": "120106", "name": "红桥区"},
      {"id": "120110", "name": "东丽区"},
      {"id": "120111", "name": "西青区"},
      {"id": "120112", "name": "津南区"},
      {"id": "120113", "name": "北辰区"},
      {"id": "120114", "name": "武清区"},
      {"id": "120115", "name": "宝坻区"},
      {"id": "120116", "name": "滨海新区"},
      {"id": "120117", "name": "宁河区"},
      {"id": "120118", "name": "静海区"},
      {"id": "120119", "name": "蓟州区"},
    ],
    // 河北省
    "130000": [
      {"id": "130100", "name": "石家庄市"},
      {"id": "130200", "name": "唐山市"},
      {"id": "130300", "name": "秦皇岛市"},
      {"id": "130400", "name": "邯郸市"},
      {"id": "130500", "name": "邢台市"},
      {"id": "130600", "name": "保定市"},
      {"id": "130700", "name": "张家口市"},
      {"id": "130800", "name": "承德市"},
      {"id": "130900", "name": "沧州市"},
      {"id": "131000", "name": "廊坊市"},
      {"id": "131100", "name": "衡水市"},
    ],
    // 山西省
    "140000": [
      {"id": "140100", "name": "太原市"},
      {"id": "140200", "name": "大同市"},
      {"id": "140300", "name": "阳泉市"},
      {"id": "140400", "name": "长治市"},
      {"id": "140500", "name": "晋城市"},
      {"id": "140600", "name": "朔州市"},
      {"id": "140700", "name": "晋中市"},
      {"id": "140800", "name": "运城市"},
      {"id": "140900", "name": "忻州市"},
      {"id": "141000", "name": "临汾市"},
      {"id": "141100", "name": "吕梁市"},
    ],
    // 内蒙古自治区
    "150000": [
      {"id": "150100", "name": "呼和浩特市"},
      {"id": "150200", "name": "包头市"},
      {"id": "150300", "name": "乌海市"},
      {"id": "150400", "name": "赤峰市"},
      {"id": "150500", "name": "通辽市"},
      {"id": "150600", "name": "鄂尔多斯市"},
      {"id": "150700", "name": "呼伦贝尔市"},
      {"id": "150800", "name": "巴彦淖尔市"},
      {"id": "150900", "name": "乌兰察布市"},
      {"id": "152200", "name": "兴安盟"},
      {"id": "152500", "name": "锡林郭勒盟"},
      {"id": "152900", "name": "阿拉善盟"},
    ],

    // ================== 东北地区 ==================
    // 辽宁省
    "210000": [
      {"id": "210100", "name": "沈阳市"},
      {"id": "210200", "name": "大连市"},
      {"id": "210300", "name": "鞍山市"},
      {"id": "210400", "name": "抚顺市"},
      {"id": "210500", "name": "本溪市"},
      {"id": "210600", "name": "丹东市"},
      {"id": "210700", "name": "锦州市"},
      {"id": "210800", "name": "营口市"},
      {"id": "210900", "name": "阜新市"},
      {"id": "211000", "name": "辽阳市"},
      {"id": "211100", "name": "盘锦市"},
      {"id": "211200", "name": "铁岭市"},
      {"id": "211300", "name": "朝阳市"},
      {"id": "211400", "name": "葫芦岛市"},
    ],
    // 吉林省
    "220000": [
      {"id": "220100", "name": "长春市"},
      {"id": "220200", "name": "吉林市"},
      {"id": "220300", "name": "四平市"},
      {"id": "220400", "name": "辽源市"},
      {"id": "220500", "name": "通化市"},
      {"id": "220600", "name": "白山市"},
      {"id": "220700", "name": "松原市"},
      {"id": "220800", "name": "白城市"},
      {"id": "222400", "name": "延边朝鲜族自治州"},
    ],
    // 黑龙江省
    "230000": [
      {"id": "230100", "name": "哈尔滨市"},
      {"id": "230200", "name": "齐齐哈尔市"},
      {"id": "230300", "name": "鸡西市"},
      {"id": "230400", "name": "鹤岗市"},
      {"id": "230500", "name": "双鸭山市"},
      {"id": "230600", "name": "大庆市"},
      {"id": "230700", "name": "伊春市"},
      {"id": "230800", "name": "佳木斯市"},
      {"id": "230900", "name": "七台河市"},
      {"id": "231000", "name": "牡丹江市"},
      {"id": "231100", "name": "黑河市"},
      {"id": "231200", "name": "绥化市"},
      {"id": "232700", "name": "大兴安岭地区"},
    ],

    // ================== 华东地区 ==================
    // 上海市 (直辖市 -> 区)
    "310000": [
      {"id": "310101", "name": "黄浦区"},
      {"id": "310104", "name": "徐汇区"},
      {"id": "310105", "name": "长宁区"},
      {"id": "310106", "name": "静安区"},
      {"id": "310107", "name": "普陀区"},
      {"id": "310109", "name": "虹口区"},
      {"id": "310110", "name": "杨浦区"},
      {"id": "310112", "name": "闵行区"},
      {"id": "310113", "name": "宝山区"},
      {"id": "310114", "name": "嘉定区"},
      {"id": "310115", "name": "浦东新区"},
      {"id": "310116", "name": "金山区"},
      {"id": "310117", "name": "松江区"},
      {"id": "310118", "name": "青浦区"},
      {"id": "310120", "name": "奉贤区"},
      {"id": "310151", "name": "崇明区"},
    ],
    // 江苏省
    "320000": [
      {"id": "320100", "name": "南京市"},
      {"id": "320200", "name": "无锡市"},
      {"id": "320300", "name": "徐州市"},
      {"id": "320400", "name": "常州市"},
      {"id": "320500", "name": "苏州市"},
      {"id": "320600", "name": "南通市"},
      {"id": "320700", "name": "连云港市"},
      {"id": "320800", "name": "淮安市"},
      {"id": "320900", "name": "盐城市"},
      {"id": "321000", "name": "扬州市"},
      {"id": "321100", "name": "镇江市"},
      {"id": "321200", "name": "泰州市"},
      {"id": "321300", "name": "宿迁市"},
    ],
    // 浙江省
    "330000": [
      {"id": "330100", "name": "杭州市"},
      {"id": "330200", "name": "宁波市"},
      {"id": "330300", "name": "温州市"},
      {"id": "330400", "name": "嘉兴市"},
      {"id": "330500", "name": "湖州市"},
      {"id": "330600", "name": "绍兴市"},
      {"id": "330700", "name": "金华市"},
      {"id": "330800", "name": "衢州市"},
      {"id": "330900", "name": "舟山市"},
      {"id": "331000", "name": "台州市"},
      {"id": "331100", "name": "丽水市"},
    ],
    // 安徽省
    "340000": [
      {"id": "340100", "name": "合肥市"},
      {"id": "340200", "name": "芜湖市"},
      {"id": "340300", "name": "蚌埠市"},
      {"id": "340400", "name": "淮南市"},
      {"id": "340500", "name": "马鞍山市"},
      {"id": "340600", "name": "淮北市"},
      {"id": "340700", "name": "铜陵市"},
      {"id": "340800", "name": "安庆市"},
      {"id": "341000", "name": "黄山市"},
      {"id": "341100", "name": "滁州市"},
      {"id": "341200", "name": "阜阳市"},
      {"id": "341300", "name": "宿州市"},
      {"id": "341500", "name": "六安市"},
      {"id": "341600", "name": "亳州市"},
      {"id": "341700", "name": "池州市"},
      {"id": "341800", "name": "宣城市"},
    ],
    // 福建省
    "350000": [
      {"id": "350100", "name": "福州市"},
      {"id": "350200", "name": "厦门市"},
      {"id": "350300", "name": "莆田市"},
      {"id": "350400", "name": "三明市"},
      {"id": "350500", "name": "泉州市"},
      {"id": "350600", "name": "漳州市"},
      {"id": "350700", "name": "南平市"},
      {"id": "350800", "name": "龙岩市"},
      {"id": "350900", "name": "宁德市"},
    ],
    // 江西省
    "360000": [
      {"id": "360100", "name": "南昌市"},
      {"id": "360200", "name": "景德镇市"},
      {"id": "360300", "name": "萍乡市"},
      {"id": "360400", "name": "九江市"},
      {"id": "360500", "name": "新余市"},
      {"id": "360600", "name": "鹰潭市"},
      {"id": "360700", "name": "赣州市"},
      {"id": "360800", "name": "吉安市"},
      {"id": "360900", "name": "宜春市"},
      {"id": "361000", "name": "抚州市"},
      {"id": "361100", "name": "上饶市"},
    ],
    // 山东省
    "370000": [
      {"id": "370100", "name": "济南市"},
      {"id": "370200", "name": "青岛市"},
      {"id": "370300", "name": "淄博市"},
      {"id": "370400", "name": "枣庄市"},
      {"id": "370500", "name": "东营市"},
      {"id": "370600", "name": "烟台市"},
      {"id": "370700", "name": "潍坊市"},
      {"id": "370800", "name": "济宁市"},
      {"id": "370900", "name": "泰安市"},
      {"id": "371000", "name": "威海市"},
      {"id": "371100", "name": "日照市"},
      {"id": "371300", "name": "临沂市"},
      {"id": "371400", "name": "德州市"},
      {"id": "371500", "name": "聊城市"},
      {"id": "371600", "name": "滨州市"},
      {"id": "371700", "name": "菏泽市"},
    ],

    // ================== 华中地区 ==================
    // 河南省
    "410000": [
      {"id": "410100", "name": "郑州市"},
      {"id": "410200", "name": "开封市"},
      {"id": "410300", "name": "洛阳市"},
      {"id": "410400", "name": "平顶山市"},
      {"id": "410500", "name": "安阳市"},
      {"id": "410600", "name": "鹤壁市"},
      {"id": "410700", "name": "新乡市"},
      {"id": "410800", "name": "焦作市"},
      {"id": "410900", "name": "濮阳市"},
      {"id": "411000", "name": "许昌市"},
      {"id": "411100", "name": "漯河市"},
      {"id": "411200", "name": "三门峡市"},
      {"id": "411300", "name": "南阳市"},
      {"id": "411400", "name": "商丘市"},
      {"id": "411500", "name": "信阳市"},
      {"id": "411600", "name": "周口市"},
      {"id": "411700", "name": "驻马店市"},
      {"id": "419000", "name": "直辖县级行政区划"},
    ],
    // 湖北省
    "420000": [
      {"id": "420100", "name": "武汉市"},
      {"id": "420200", "name": "黄石市"},
      {"id": "420300", "name": "十堰市"},
      {"id": "420500", "name": "宜昌市"},
      {"id": "420600", "name": "襄阳市"},
      {"id": "420700", "name": "鄂州市"},
      {"id": "420800", "name": "荆门市"},
      {"id": "420900", "name": "孝感市"},
      {"id": "421000", "name": "荆州市"},
      {"id": "421100", "name": "黄冈市"},
      {"id": "421200", "name": "咸宁市"},
      {"id": "421300", "name": "随州市"},
      {"id": "422800", "name": "恩施土家族苗族自治州"},
      {"id": "429000", "name": "直辖县级行政区划"},
    ],
    // 湖南省
    "430000": [
      {"id": "430100", "name": "长沙市"},
      {"id": "430200", "name": "株洲市"},
      {"id": "430300", "name": "湘潭市"},
      {"id": "430400", "name": "衡阳市"},
      {"id": "430500", "name": "邵阳市"},
      {"id": "430600", "name": "岳阳市"},
      {"id": "430700", "name": "常德市"},
      {"id": "430800", "name": "张家界市"},
      {"id": "430900", "name": "益阳市"},
      {"id": "431000", "name": "郴州市"},
      {"id": "431100", "name": "永州市"},
      {"id": "431200", "name": "怀化市"},
      {"id": "431300", "name": "娄底市"},
      {"id": "433100", "name": "湘西土家族苗族自治州"},
    ],

    // ================== 华南地区 ==================
    // 广东省
    "440000": [
      {"id": "440100", "name": "广州市"},
      {"id": "440200", "name": "韶关市"},
      {"id": "440300", "name": "深圳市"},
      {"id": "440400", "name": "珠海市"},
      {"id": "440500", "name": "汕头市"},
      {"id": "440600", "name": "佛山市"},
      {"id": "440700", "name": "江门市"},
      {"id": "440800", "name": "湛江市"},
      {"id": "440900", "name": "茂名市"},
      {"id": "441200", "name": "肇庆市"},
      {"id": "441300", "name": "惠州市"},
      {"id": "441400", "name": "梅州市"},
      {"id": "441500", "name": "汕尾市"},
      {"id": "441600", "name": "河源市"},
      {"id": "441700", "name": "阳江市"},
      {"id": "441800", "name": "清远市"},
      {"id": "441900", "name": "东莞市"},
      {"id": "442000", "name": "中山市"},
      {"id": "445100", "name": "潮州市"},
      {"id": "445200", "name": "揭阳市"},
      {"id": "445300", "name": "云浮市"},
    ],
    // 广西壮族自治区
    "450000": [
      {"id": "450100", "name": "南宁市"},
      {"id": "450200", "name": "柳州市"},
      {"id": "450300", "name": "桂林市"},
      {"id": "450400", "name": "梧州市"},
      {"id": "450500", "name": "北海市"},
      {"id": "450600", "name": "防城港市"},
      {"id": "450700", "name": "钦州市"},
      {"id": "450800", "name": "贵港市"},
      {"id": "450900", "name": "玉林市"},
      {"id": "451000", "name": "百色市"},
      {"id": "451100", "name": "贺州市"},
      {"id": "451200", "name": "河池市"},
      {"id": "451300", "name": "来宾市"},
      {"id": "451400", "name": "崇左市"},
    ],
    // 海南省
    "460000": [
      {"id": "460100", "name": "海口市"},
      {"id": "460200", "name": "三亚市"},
      {"id": "460300", "name": "三沙市"},
      {"id": "460400", "name": "儋州市"},
      {"id": "469000", "name": "直辖县级行政区划"},
    ],

    // ================== 西南地区 ==================
    // 重庆市 (直辖市 -> 区)
    "500000": [
      {"id": "500101", "name": "万州区"},
      {"id": "500102", "name": "涪陵区"},
      {"id": "500103", "name": "渝中区"},
      {"id": "500104", "name": "大渡口区"},
      {"id": "500105", "name": "江北区"},
      {"id": "500106", "name": "沙坪坝区"},
      {"id": "500107", "name": "九龙坡区"},
      {"id": "500108", "name": "南岸区"},
      {"id": "500109", "name": "北碚区"},
      {"id": "500110", "name": "綦江区"},
      {"id": "500111", "name": "大足区"},
      {"id": "500112", "name": "渝北区"},
      {"id": "500113", "name": "巴南区"},
      {"id": "500114", "name": "黔江区"},
      {"id": "500115", "name": "长寿区"},
      {"id": "500116", "name": "江津区"},
      {"id": "500117", "name": "合川区"},
      {"id": "500118", "name": "永川区"},
      {"id": "500119", "name": "南川区"},
      {"id": "500120", "name": "璧山区"},
      {"id": "500151", "name": "铜梁区"},
      {"id": "500152", "name": "潼南区"},
      {"id": "500153", "name": "荣昌区"},
      {"id": "500154", "name": "开州区"},
      {"id": "500155", "name": "梁平区"},
      {"id": "500156", "name": "武隆区"},
      {"id": "500200", "name": "县级行政区划"},
    ],
    // 四川省
    "510000": [
      {"id": "510100", "name": "成都市"},
      {"id": "510300", "name": "自贡市"},
      {"id": "510400", "name": "攀枝花市"},
      {"id": "510500", "name": "泸州市"},
      {"id": "510600", "name": "德阳市"},
      {"id": "510700", "name": "绵阳市"},
      {"id": "510800", "name": "广元市"},
      {"id": "510900", "name": "遂宁市"},
      {"id": "511000", "name": "内江市"},
      {"id": "511100", "name": "乐山市"},
      {"id": "511300", "name": "南充市"},
      {"id": "511400", "name": "眉山市"},
      {"id": "511500", "name": "宜宾市"},
      {"id": "511600", "name": "广安市"},
      {"id": "511700", "name": "达州市"},
      {"id": "511800", "name": "雅安市"},
      {"id": "511900", "name": "巴中市"},
      {"id": "512000", "name": "资阳市"},
      {"id": "513200", "name": "阿坝藏族羌族自治州"},
      {"id": "513300", "name": "甘孜藏族自治州"},
      {"id": "513400", "name": "凉山彝族自治州"},
    ],
    // 贵州省
    "520000": [
      {"id": "520100", "name": "贵阳市"},
      {"id": "520200", "name": "六盘水市"},
      {"id": "520300", "name": "遵义市"},
      {"id": "520400", "name": "安顺市"},
      {"id": "520500", "name": "毕节市"},
      {"id": "520600", "name": "铜仁市"},
      {"id": "522300", "name": "黔西南布依族苗族自治州"},
      {"id": "522600", "name": "黔东南苗族侗族自治州"},
      {"id": "522700", "name": "黔南布依族苗族自治州"},
    ],
    // 云南省
    "530000": [
      {"id": "530100", "name": "昆明市"},
      {"id": "530300", "name": "曲靖市"},
      {"id": "530400", "name": "玉溪市"},
      {"id": "530500", "name": "保山市"},
      {"id": "530600", "name": "昭通市"},
      {"id": "530700", "name": "丽江市"},
      {"id": "530800", "name": "普洱市"},
      {"id": "530900", "name": "临沧市"},
      {"id": "532300", "name": "楚雄彝族自治州"},
      {"id": "532500", "name": "红河哈尼族彝族自治州"},
      {"id": "532600", "name": "文山壮族苗族自治州"},
      {"id": "532800", "name": "西双版纳傣族自治州"},
      {"id": "532900", "name": "大理白族自治州"},
      {"id": "533100", "name": "德宏傣族景颇族自治州"},
      {"id": "533300", "name": "怒江傈僳族自治州"},
      {"id": "533400", "name": "迪庆藏族自治州"},
    ],
    // 西藏自治区
    "540000": [
      {"id": "540100", "name": "拉萨市"},
      {"id": "540200", "name": "日喀则市"},
      {"id": "540300", "name": "昌都市"},
      {"id": "540400", "name": "林芝市"},
      {"id": "540500", "name": "山南市"},
      {"id": "540600", "name": "那曲市"},
      {"id": "542500", "name": "阿里地区"},
    ],

    // ================== 西北地区 ==================
    // 陕西省
    "610000": [
      {"id": "610100", "name": "西安市"},
      {"id": "610200", "name": "铜川市"},
      {"id": "610300", "name": "宝鸡市"},
      {"id": "610400", "name": "咸阳市"},
      {"id": "610500", "name": "渭南市"},
      {"id": "610600", "name": "延安市"},
      {"id": "610700", "name": "汉中市"},
      {"id": "610800", "name": "榆林市"},
      {"id": "610900", "name": "安康市"},
      {"id": "611000", "name": "商洛市"},
    ],
    // 甘肃省
    "620000": [
      {"id": "620100", "name": "兰州市"},
      {"id": "620200", "name": "嘉峪关市"},
      {"id": "620300", "name": "金昌市"},
      {"id": "620400", "name": "白银市"},
      {"id": "620500", "name": "天水市"},
      {"id": "620600", "name": "武威市"},
      {"id": "620700", "name": "张掖市"},
      {"id": "620800", "name": "平凉市"},
      {"id": "620900", "name": "酒泉市"},
      {"id": "621000", "name": "庆阳市"},
      {"id": "621100", "name": "定西市"},
      {"id": "621200", "name": "陇南市"},
      {"id": "622900", "name": "临夏回族自治州"},
      {"id": "623000", "name": "甘南藏族自治州"},
    ],
    // 青海省
    "630000": [
      {"id": "630100", "name": "西宁市"},
      {"id": "630200", "name": "海东市"},
      {"id": "632200", "name": "海北藏族自治州"},
      {"id": "632300", "name": "黄南藏族自治州"},
      {"id": "632500", "name": "海南藏族自治州"},
      {"id": "632600", "name": "果洛藏族自治州"},
      {"id": "632700", "name": "玉树藏族自治州"},
      {"id": "632800", "name": "海西蒙古族藏族自治州"},
    ],
    // 宁夏回族自治区
    "640000": [
      {"id": "640100", "name": "银川市"},
      {"id": "640200", "name": "石嘴山市"},
      {"id": "640300", "name": "吴忠市"},
      {"id": "640400", "name": "固原市"},
      {"id": "640500", "name": "中卫市"},
    ],
    // 新疆维吾尔自治区
    "650000": [
      {"id": "650100", "name": "乌鲁木齐市"},
      {"id": "650200", "name": "克拉玛依市"},
      {"id": "650400", "name": "吐鲁番市"},
      {"id": "650500", "name": "哈密市"},
      {"id": "652300", "name": "昌吉回族自治州"},
      {"id": "652700", "name": "博尔塔拉蒙古自治州"},
      {"id": "652800", "name": "巴音郭楞蒙古自治州"},
      {"id": "652900", "name": "阿克苏地区"},
      {"id": "653000", "name": "克孜勒苏柯尔克孜自治州"},
      {"id": "653100", "name": "喀什地区"},
      {"id": "653200", "name": "和田地区"},
      {"id": "654000", "name": "伊犁哈萨克自治州"},
      {"id": "654200", "name": "塔城地区"},
      {"id": "654300", "name": "阿勒泰地区"},
      {"id": "659000", "name": "自治区直辖县级行政区划"},
    ],

    // ================== 港澳台 ==================
    // 台湾省
    "710000": [
      {"id": "710100", "name": "台北市"},
      {"id": "710200", "name": "高雄市"},
      {"id": "710300", "name": "台南市"},
      {"id": "710400", "name": "台中市"},
      {"id": "710600", "name": "南投县"},
      {"id": "710700", "name": "基隆市"},
      {"id": "710800", "name": "新竹市"},
      {"id": "710900", "name": "嘉义市"},
      {"id": "711100", "name": "新北市"},
      {"id": "711200", "name": "宜兰县"},
      {"id": "711300", "name": "新竹县"},
      {"id": "711400", "name": "桃园市"},
      {"id": "711500", "name": "苗栗县"},
      {"id": "711700", "name": "彰化县"},
      {"id": "711900", "name": "嘉义县"},
      {"id": "712100", "name": "云林县"},
      {"id": "712400", "name": "屏东县"},
      {"id": "712500", "name": "台东县"},
      {"id": "712600", "name": "花莲县"},
      {"id": "712700", "name": "澎湖县"},
    ],
    // 香港特别行政区
    "810000": [
      {"id": "810100", "name": "香港岛"},
      {"id": "810200", "name": "九龙"},
      {"id": "810300", "name": "新界"},
    ],
    // 澳门特别行政区
    "820000": [
      {"id": "820100", "name": "澳门半岛"},
      {"id": "820200", "name": "离岛"},
    ],
  };
}
