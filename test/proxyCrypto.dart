import 'dart:convert';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as enc; // 仅用于 Hex 转 Bytes，也可以自己写
import 'package:pointycastle/export.dart' as pc;

void main() {
  // 1. 准备 Key 和 IV
  const keyStr = 'wrdvpnisthebest!';
  const ivStr = 'wrdvpnisthebest!';

  const hexLib = 'fcfe43d23e2a7d1e7b0c9ce29b5b';

  // case B: i.yzu.edu.cn (12字节)
  const hexI = 'f9b95886327e6d546b468aa2';

  print('--- 开始解密 ---');

  print('结果1: ${decryptManualCFB(hexLib, keyStr, ivStr)}');
  // 预期: lib.yzu.edu.cn

  print('结果2: ${decryptManualCFB(hexI, keyStr, ivStr)}');
  // 预期: i.yzu.edu.cn
}

/// 手动实现 AES-CFB-128 解密
/// 能够处理任意长度（包括小于16字节）的数据
String decryptManualCFB(String hexStr, String keyStr, String ivStr) {
  // 1. 转换基础数据
  final keyBytes = Uint8List.fromList(utf8.encode(keyStr));
  final ivBytes = Uint8List.fromList(utf8.encode(ivStr));
  final encryptedBytes = enc.Encrypted.fromBase16(hexStr).bytes;

  // 2. 初始化 AES 引擎 (注意：CFB 模式下，底层 AES 永远是加密模式)
  final engine = pc.AESEngine();
  engine.init(true, pc.KeyParameter(keyBytes));

  final out = Uint8List(encryptedBytes.length);
  final blockSize = 16;

  // vector 初始值为 IV
  var vector = Uint8List.fromList(ivBytes);

  // 3. 循环处理每一个块 (包括最后一个不足16字节的块)
  for (var i = 0; i < encryptedBytes.length; i += blockSize) {
    // A. 生成掩码 (Mask): 用 AES 加密当前的 vector
    var mask = Uint8List(blockSize);
    engine.processBlock(vector, 0, mask, 0);

    // B. 计算当前需要处理的字节数 (如果是最后一段，可能少于16)
    var count = encryptedBytes.length - i;
    if (count > blockSize) count = blockSize;

    // C. 异或运算 (XOR): 明文 = 密文 ^ Mask
    for (var j = 0; j < count; j++) {
      out[i + j] = encryptedBytes[i + j] ^ mask[j];
    }

    // D. 更新 Vector (反馈): 下一轮的 vector 就是当前的“密文块”
    // CFB-128 标准：Next Vector = Previous Ciphertext Block
    if (count == blockSize) {
      // 只有当存在下一个块时，才需要更新 vector
      // 且 vector 必须是完整的 16 字节密文
      vector = encryptedBytes.sublist(i, i + blockSize);
    }
  }

  return utf8.decode(out);
}
