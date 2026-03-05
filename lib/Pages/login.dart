import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yleaf/SharedPerfs/user_info.dart';
import '../HttpClient/http_client.dart';

// 古希腊掌管登录的神
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.nextRoute});
  final String? nextRoute;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final TextEditingController uidController;
  late final TextEditingController pwController;
  @override
  void initState() {
    super.initState();
    uidController = TextEditingController();
    pwController = TextEditingController();
  }

  @override
  void dispose() {
    uidController.dispose();
    pwController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('登录'), automaticallyImplyLeading: false),
      body: Container(
        margin: EdgeInsets.all(24),
        child: Column(
          spacing: 24,
          children: [
            TextField(
              controller: uidController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                label: Text('学号'),
                hintText: '纯数字',
                border: OutlineInputBorder(),
              ),
            ),
            TextField(
              controller: pwController,
              obscureText: true,
              decoration: const InputDecoration(
                label: Text('密码'),
                hintText: '大写字母加数字和特殊字符',
                border: OutlineInputBorder(),
              ),
            ),
            ElevatedButton.icon(
              icon: Icon(Icons.login),
              label: Text('登录'),
              onPressed: () async {
                final user = await User.getInstance();
                user.uid = uidController.text;
                user.password = pwController.text;
                await Client.instance.cookieJar.deleteAll();
                if (widget.nextRoute == null) {
                  Navigator.of(context).pushNamed('/');
                } else {
                  Navigator.of(context).popAndPushNamed(widget.nextRoute!);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
