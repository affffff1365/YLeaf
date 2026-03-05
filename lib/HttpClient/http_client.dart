import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/io.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:encrypt/encrypt.dart';
import '../SharedPerfs/user_info.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:pointycastle/export.dart' as pc;

class Client {
  late Dio dio;
  late CookieJar cookieJar;

  // 单例对象
  static Client? _instance;

  // 私有构造函数
  Client._init() {
    dio = Dio(
      BaseOptions(
        contentType: Headers.formUrlEncodedContentType,
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36',
          'Connection': 'close',
        },
        followRedirects: false,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 10),
      ),
    );
    if (kDebugMode) {
      dio.interceptors.add(
        PrettyDioLogger(
          requestHeader: true, // 打印请求头
          requestBody: true, // 打印请求体 (POST数据)
          responseBody: true, // 打印响应体 (JSON数据)
          responseHeader: true, // 响应头通常不重要，可以关掉
          error: true, // 打印错误信息
          compact: true, // 是否压缩输出
          maxWidth: 90, // 设置打印宽度
        ),
      );
    }
    cookieJar = CookieJar();
    dio.interceptors.add(_Proxy(dio)); //检测到非proxy请求会走
    dio.interceptors.add(_CookieCleaner()); //只有检测到不标准setCookie会走
    dio.interceptors.add(CookieManager(cookieJar));
    dio.interceptors.add(_RedirectAndLogin(dio)); //只有重定向error走

    // 处理自签名证书
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.badCertificateCallback = (cert, host, port) => true;
        return client;
      },
    );
  }

  // 获取单例
  static Client get instance {
    _instance ??= Client._init();
    return _instance!;
  }
}

/// 专门处理学校重定向登录的逻辑拦截器,只有重定向的error走
class _RedirectAndLogin extends Interceptor {
  final Dio dio;

  _RedirectAndLogin(this.dio);

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final response = err.response;

    // 处理重定向逻辑,有可能包含登录
    if (response?.statusCode == 302) {
      var location = Uri.parse(response?.headers.value('location') ?? '');
      if (location.host.isEmpty) {
        //修补重定向路径,因为有时候返回没有origin
        location = location.replace(
          scheme: response?.realUri.scheme,
          host: response?.realUri.host,
          port: response?.realUri.port,
        );
      }
      // 情况 1: 跳转登录的请求
      if (location.path.contains('/login') &&
          location.query.contains('service')) {
        final user = await User.getInstance();
        final res = await _login(user.uid!, user.password!, location);
        return handler.resolve(res);
      }
      // 情况 2: 普通重定向
      else {
        final res = await dio.getUri(location);
        return handler.resolve(res);
      }
    }

    // 如果以上都没拦截处理，继续抛出错误
    super.onError(err, handler);
  }

  Future<Response> _login(String uid, String password, Uri uri) async {
    // 1. 获取 CSRF Token
    var res = await dio.getUri(uri);

    final htmlText = res.data.toString();
    final regExp = RegExp(r'login-page-flowkey">(.+?)</p>');
    final match = regExp.firstMatch(htmlText);
    //获取不到大概率是因为cookie保留直接重定向到ticket了
    if (match == null) return res;

    final csrf = match.group(1);

    // 2. 加密密码
    final rnd = Random.secure();
    final keyBytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    final keyB64 = base64Encode(keyBytes);
    final key = Key(Uint8List.fromList(keyBytes));
    final encrypter = Encrypter(AES(key, mode: AESMode.ecb));
    final enPassword = encrypter.encrypt(password).base64;
    final enCaptcha = encrypter.encrypt('{}').base64;

    final formData = {
      "username": uid,
      "type": "UsernamePassword",
      "_eventId": "submit",
      "geolocation": "",
      "execution": csrf,
      "captcha_code": "",
      "croypto": keyB64,
      "password": enPassword,
      "captcha_payload": enCaptcha,
    };
    // 3. 提交登录
    return await dio.post(uri.origin + uri.path, data: formData);
  }
}

// 专门处理学校返回setCookie的expire字段不标准的问题
class _CookieCleaner extends Interceptor {
  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    // 直接检测所有的setcookie
    final setCookie = response.headers['set-cookie'];

    if (setCookie != null && setCookie.isNotEmpty) {
      final fixedCookies = setCookie.map((str) {
        return str.replaceAll(
          //这种格式的cookie不标准,所以可以通杀
          RegExp(r'expires=.+?:\d{2}:\d{2}', caseSensitive: false),
          '',
        );
      }).toList();
      response.headers.set('set-cookie', fixedCookies);
    }
    handler.next(response);
  }
}

//添加学校的vpn代理,这样就能校外访问,只有非proxy请求会走
class _Proxy extends Interceptor {
  final Dio dio;
  static const String proxyHost = 'webvpn.yzu.edu.cn';
  static const List<String> whiteList = [
    'ydjwxs.yzu.edu.cn',
    'jxpg.yzu.edu.cn',
  ]; //走代理的域名或ip

  _Proxy(this.dio);

  //检测是否连接并且认证过校园网,目前废弃
  Future<bool> isCampusNetwork___() async {
    try {
      var res = await dio.get(
        'http://10.245.2.19',
        options: Options(receiveTimeout: Duration(milliseconds: 1000)),
      );
      final reg = RegExp(r"href='(.*)'</script>");
      final match = reg.firstMatch(res.data.toString());
      final url = match?.group(1);
      if (url == null) {
        print('校园网已认证过');
        return true;
      }
      ;
      final uri = Uri.parse(url);
      await dio.getUri(uri);
      final uid = (await User.getInstance()).uid;
      for (String service in ['移动互联网服务', '联通互联网服务', '电信互联网服务']) {
        final res = await dio.post(
          'http://10.245.2.19/eportal/InterFace.do?method=loginOfCas',
          data: {
            "userId": uid.toString(),
            "flag": "casauthofservicecheck",
            "service": Uri.encodeFull(service),
            "queryString": uri.query,
            "operatorPwd": "",
            "operatorUserId": "",
            "passwordEncrypt": "false",
            "rememberService": "true",
          },
        );
        if (jsonDecode(res.data)?['result'] == 'success') {
          print('校园网认证成功');
          return true;
        }
      }
      print('校园网认证失败');
      return false;
    } catch (e) {
      print('校园网认证失败 ($e) ');
      return false;
    }
  }

  //检测是否连接校园网
  Future<bool> _isCampusNetwork() async {
    try {
      // 尝试建立 TCP 连接,如果能连上，说明绝对在校园网
      final socket = await Socket.connect(
        '10.245.2.19',
        80,
        timeout: Duration(milliseconds: 100), //内网通常很快
      );
      socket.destroy(); // 握手成功立马断开，不占资源
      print('TCP 连接成功，处于校园网');
      return true;
    } catch (e) {
      print('TCP 连接失败 ($e)，处于外网');
      return false;
    }
  }

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    //过滤需要的代理的请求
    if (whiteList.contains(options.uri.host)) {
      if (!(await _isCampusNetwork())) {
        try {
          //登录,如果登陆过会直接重定向回来
          await dio.get('https://${proxyHost}/login?cas_login=true');
          final subHost = _WrdVpnCipher.encrypt(options.uri.host);
          final uri = options.uri.replace(
            scheme: 'https',
            host: proxyHost,
            path:
                options.uri.scheme +
                '-${options.uri.port}' +
                '/77726476706e69737468656265737421' + //'wrdvpnisthebest!'的hex编码
                subHost +
                options.uri.path,
          );
          debugPrint('[vpn代理成功]${options.uri}');
          options.path = uri.toString();
          return handler.next(options);
        } on Exception catch (e, s) {
          debugPrint('[vpn代理失败]${options.uri}');
          return handler.reject(
            DioException.connectionError(
              requestOptions: options,
              reason: '校外vpn代理失败',
              error: e,
            ),
          );
        }
      }
    }
    print('[不走vpn代理]${options.uri}');

    super.onRequest(options, handler);
  }
}

//超级难的代理加解密
class _WrdVpnCipher {
  // 固定的 Key 和 IV 配置
  static const String _keyStr = 'wrdvpnisthebest!';
  static const String _ivStr = 'wrdvpnisthebest!';
  static const int _blockSize = 16;

  /// 加密：输入域名/链接 (例如 "lib.yzu.edu.cn") -> 输出 Hex 字符串
  static String encrypt(String plainText) {
    if (plainText.isEmpty) return '';

    // 1. 准备数据
    final keyBytes = Uint8List.fromList(utf8.encode(_keyStr));
    final ivBytes = Uint8List.fromList(utf8.encode(_ivStr));
    final inputBytes = Uint8List.fromList(utf8.encode(plainText));

    // 2. 初始化 AES 引擎 (加密模式)
    final engine = pc.AESEngine();
    engine.init(true, pc.KeyParameter(keyBytes));

    final out = Uint8List(inputBytes.length);
    var vector = Uint8List.fromList(ivBytes); // 初始向量为 IV

    // 3. 循环处理
    for (var i = 0; i < inputBytes.length; i += _blockSize) {
      // 生成掩码 (Mask)
      var mask = Uint8List(_blockSize);
      engine.processBlock(vector, 0, mask, 0);

      // 计算当前块长度
      var count = inputBytes.length - i;
      if (count > _blockSize) count = _blockSize;

      // 异或运算: 密文 = 明文 ^ Mask
      for (var j = 0; j < count; j++) {
        out[i + j] = inputBytes[i + j] ^ mask[j];
      }

      // 更新 Vector: 加密时，Next Vector 是刚刚生成的“密文块”
      if (count == _blockSize && (i + _blockSize) < inputBytes.length) {
        vector = out.sublist(i, i + _blockSize);
      }
    }

    // 4. 转为 Hex 字符串
    return Encrypted(out).base16.toLowerCase();
  }

  /// 解密：输入 Hex 字符串 -> 输出 原始域名/链接
  static String decrypt(String hexText) {
    if (hexText.isEmpty) return '';

    // 1. 准备数据
    final keyBytes = Uint8List.fromList(utf8.encode(_keyStr));
    final ivBytes = Uint8List.fromList(utf8.encode(_ivStr));
    // 将 Hex 字符串转为字节数组
    final inputBytes = Encrypted.fromBase16(hexText).bytes;

    // 2. 初始化 AES 引擎 (注意：CFB 解密底层依然使用 AES Encrypt 模式生成掩码)
    final engine = pc.AESEngine();
    engine.init(true, pc.KeyParameter(keyBytes));

    final out = Uint8List(inputBytes.length);
    var vector = Uint8List.fromList(ivBytes); // 初始向量为 IV

    // 3. 循环处理
    for (var i = 0; i < inputBytes.length; i += _blockSize) {
      // 生成掩码 (Mask)
      var mask = Uint8List(_blockSize);
      engine.processBlock(vector, 0, mask, 0);

      // 计算当前块长度
      var count = inputBytes.length - i;
      if (count > _blockSize) count = _blockSize;

      // 异或运算: 明文 = 密文 ^ Mask
      for (var j = 0; j < count; j++) {
        out[i + j] = inputBytes[i + j] ^ mask[j];
      }

      // 更新 Vector: 解密时，Next Vector 是输入的“密文块”
      // 必须在处理下一个块之前，保存当前的密文块作为下一次的向量
      if (count == _blockSize && (i + _blockSize) < inputBytes.length) {
        vector = inputBytes.sublist(i, i + _blockSize);
      }
    }

    // 4. 转为 UTF-8 字符串
    return utf8.decode(out);
  }
}
