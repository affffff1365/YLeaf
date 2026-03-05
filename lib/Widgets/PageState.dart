import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

///加载页面
class LoadingPage extends StatelessWidget {
  const LoadingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(strokeCap: StrokeCap.round),
    );
  }
}

//报错页面
class ExceptionPage extends StatelessWidget {
  const ExceptionPage({
    super.key,
    this.exception,
    this.stackTrace,
    this.refresh,
  });

  ///报错原始信息
  final Exception? exception;

  ///调用堆栈
  final StackTrace? stackTrace;

  ///重试刷新回调函数
  final void Function()? refresh;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            child: Text(
              exception.toString(),
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => ExceptionDetailedPage(
                    exception: exception,
                    stackTrace: stackTrace,
                  ),
                ),
              );
            },
          ),
          TextButton(onPressed: refresh, child: const Text('重试')),
        ],
      ),
    );
  }
}

///单独且详细的报错页面
class ExceptionDetailedPage extends StatelessWidget {
  const ExceptionDetailedPage({super.key, this.exception, this.stackTrace});

  ///报错原始信息
  final Exception? exception;

  ///调用堆栈
  final StackTrace? stackTrace;
  //TODO 详细报错页面之后估计会好看一点
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('报错信息'),
        actions: [
          IconButton(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(
                  text: 'Exception: ${exception}/nStackTrace: ${stackTrace}',
                ),
              );
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('复制成功')));
            },
            icon: Icon(Icons.copy_all),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Exception: ${exception}'),
          const SizedBox(height: 16),
          Text('StackTrace: ${stackTrace}'),
        ],
      ),
    );
  }
}

mixin StateMixin<T extends StatefulWidget> on State<T> {
  bool isloading = true;
  Exception? exception;
  StackTrace? stackTrace;

  void refresh() {
    ///刷新,默认会重置三个变量
    isloading = true;
    exception = null;
    stackTrace = null;
  }

  Widget buildState(Widget wantToPage) {
    //判断是否有异常
    if (exception != null || stackTrace != null)
      return ExceptionPage(exception: exception, refresh: refresh);
    //判断是否加载
    if (isloading) return const LoadingPage();
    //都没有就走正常页面
    return wantToPage;
  }
}
