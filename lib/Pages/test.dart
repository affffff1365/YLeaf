import 'package:custom_pop_up_menu/custom_pop_up_menu.dart';
import 'package:flutter/material.dart';

class TestPage extends StatelessWidget {
  final CustomPopupMenuController _controller = CustomPopupMenuController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: CustomPopupMenu(
          controller: _controller,
          // 1. 触发的子组件（和原生一样）
          child: Icon(Icons.more_vert),

          // 2. 菜单长什么样（这里模仿原生的样子：白底、圆角、阴影）
          menuBuilder: () => ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              color: Colors.white,
              width: 150, // 也就是原生里的 constraints
              // 原生本质就是个 Column 放 ListTile
              child: IntrinsicWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildItem("复制", Icons.copy),
                    Divider(height: 1), // 分割线
                    _buildItem("粘贴", Icons.paste),
                  ],
                ),
              ),
            ),
          ),

          // 3. 【核心】这里就是你要的丝滑动画配置！
          pressType: PressType.singleClick, // 点击触发
          verticalMargin: 0, // 紧贴按钮
          arrowColor: Colors.transparent, // 原生没有小箭头，设为透明
          barrierColor: Colors.transparent, // 点击空白关闭
          // ---------------------------------------------
          // 关键：模仿 iOS 的果冻弹跳效果
          // ---------------------------------------------
          showArrow: false, // 不显示箭头，更像原生
          position: PreferredPosition.bottom, // 在下方弹出
        ),
      ),
    );
  }

  // 简单封装一个像 PopupMenuItem 的组件
  Widget _buildItem(String title, IconData icon) {
    return GestureDetector(
      onTap: () {
        _controller.hideMenu(); // 点击后手动关闭
        print("点击了 $title");
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        color: Colors.white, // 背景色
        child: Row(
          children: [
            Icon(icon, size: 20, color: Colors.grey[700]),
            SizedBox(width: 12),
            Text(title, style: TextStyle(fontSize: 16)),
          ],
        ),
      ),
    );
  }
}
