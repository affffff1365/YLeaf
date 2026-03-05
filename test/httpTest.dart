import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/io.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:encrypt/encrypt.dart';

final dio = Dio(
  BaseOptions(
    contentType: Headers.formUrlEncodedContentType,
    headers: {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36',
      'connection': 'close',
    },
    followRedirects: false,
  ),
);
final cookieJar = CookieJar();
void main() async {
  String proxy = "PROXY 127.0.0.1:9000";
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () {
      final client = HttpClient();

      // // 1. 设置代理
      client.findProxy = (uri) {
        // 可以根据 uri 决定是否走代理，这里设置所有请求都走代理
        return proxy;
      };
      // 2. 解决 HTTPS 证书校验问题
      // 抓包工具通常使用自签名证书，如果不忽略校验，Dio 会报错 HandshakeException
      client.badCertificateCallback =
          (X509Certificate cert, String host, int port) {
            // 返回 true 表示无条件信任该证书
            return true;
          };
      client.idleTimeout = Duration.zero;
      return client;
    },
  );
  dio.interceptors.add(CookieManager(cookieJar));
  dio.interceptors.add(
    InterceptorsWrapper(
      onError: (error, handler) async {
        if (error.response?.statusCode == 302) {
          var location = error.response!.headers.value('location');
          if (location != null && location.contains('/login?service')) {
            try {
              // 执行登录逻辑
              final res = await _login("242003138", "Zhu820930@", location);
              handler.resolve(res);
              return;
            } catch (e) {
              // 登录失败，继续抛出错误
            }
          } else if (location != null) {
            if (location.startsWith('/')) {
              //sb学校评教系统重定向尼玛重你麻痹
              //给学校返回的location擦屁股,如果发现location不完整,就用当前请求的origin补充
              location = error.requestOptions.uri.origin + location;
            }
            // 普通重定向
            final res = await dio.get(location);
            handler.resolve(res);
            return;
          }
        }
        //sb学校,我草泥马,用http就算了,返回的cookie日期不标准
        if (error.response?.realUri.toString().contains(
              'http://ydjwxs.yzu.edu.cn',
            ) ==
            true) {
          final setCookie = error.response!.headers['set-cookie'];
          print(setCookie);
          if (setCookie != null && setCookie.isNotEmpty) {
            // 遍历并清洗每一个 Cookie 字符串
            final fixedCookies = setCookie.map((str) {
              // sb学校返回的cookie到期时间不标准：04-01-2026 14:39:41

              return str.replaceAll(
                RegExp(r'expires=.+?;', caseSensitive: false),
                '',
              );
            }).toList();
            // 把清洗后的 Header 放回去
            error.response!.headers.set('set-cookie', fixedCookies);
            handler.resolve(error.response!);
            return;
          }
        }
        handler.next(error);
      },
    ),
  );
  //测试地点   直接用dio
  // dio.httpClientAdapter = YzuSchoolAdapter();
  // var res = await dio.get(
  //   'http://10.245.2.19',
  //   options: Options(receiveTimeout: Duration(milliseconds: 1000)),
  // );
  // final reg = RegExp(r"href='(.*)'</script>");
  // final match = reg.firstMatch(res.data.toString());
  // final url = match?.group(1);
  // if (url == null) {
  //   print('校园网已认证过');
  //   return;
  // }

  final uri = Uri.parse(
    'https://sso.yzu.edu.cn/login?service=http:%2F%2F10.245.2.19%2Feportal%2Findex.jsp%3Fwlanuserip%3Da222be152bc25037880e548aad9a0eac%26wlanacname%3D204fb75956663440ab648612b65bef09%26ssid%3D%26nasip%3D586cbd9f283ee1edd79c04f1889b6358%26snmpagentip%3D%26mac%3D308d452ff772393b27acb3c28ad641e4%26t%3Dwireless-v2%26url%3Dfa95582fdeb195ec02fb0f0125d0e841dae514588148343e%26apmac%3D%26nasid%3D204fb75956663440ab648612b65bef09%26vid%3D3bfe9b972af848f0%26port%3D4af2d055b8ad8a0c%26nasportid%3Defc04e823eeb5679bfc7a150e5af1c464dd0f34f2053109595595ed7012bbcb87e692d048ce4fd70',
  );
  await dio.getUri(uri);
  final uid = 242003138;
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
      break;
    }
  }
  print('校园网认证失败');
}

// 自定义一个 Adapter，专门用来对付垃圾服务器
class YzuSchoolAdapter extends IOHttpClientAdapter {
  YzuSchoolAdapter()
    : super(
        createHttpClient: () {
          final client = HttpClient();
          client.badCertificateCallback = (cert, host, port) => true;
          client.idleTimeout = Duration(milliseconds: 1);
          return client;
        },
      );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream, // 改为 List<int> 以获得更好的兼容性
    Future<void>? cancelFuture,
  ) async {
    final httpClient = HttpClient();
    httpClient.badCertificateCallback = (cert, host, port) => true;
    httpClient.autoUncompress = false;

    try {
      final req = await httpClient.openUrl(options.method, options.uri);

      req.persistentConnection = false;
      req.followRedirects = false;

      // 【核心修复】：遍历 Header 时必须过滤 null 值
      options.headers.forEach((k, v) {
        if (v == null) return; // 如果值为 null，直接跳过，否则会报错
        if (k.toLowerCase() == 'content-length') return;

        // 强制转换为 String 或 List<String> 以外的 Object 处理
        req.headers.add(k, v);
      });

      if (requestStream != null) {
        await req.addStream(requestStream);
      }

      final res = await req.close();

      final responseHeaders = <String, List<String>>{};
      res.headers.forEach((key, values) {
        responseHeaders[key] = values;
      });

      final stream = res.map((chunk) {
        return Uint8List.fromList(chunk);
      });

      return ResponseBody(
        stream,
        res.statusCode,
        headers: responseHeaders,
        statusMessage: res.reasonPhrase,
        isRedirect: res.isRedirect,
      );
    } catch (e) {
      httpClient.close(force: true);
      rethrow;
    }
  }
}

Future<Response> _login(String uid, String password, String url) async {
  // 1. 获取 CSRF Token
  var res = await dio.get(url);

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
  return await dio.post('https://sso.yzu.edu.cn/login', data: formData);
}
