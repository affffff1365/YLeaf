bool checkA() {
  print('执行了 A');
  return false; // A 返回 false
}

bool checkB() {
  print('执行了 B !!!'); // 如果打印了这个，说明短路失效了
  return true;
}

void main() {
  print('--- 开始测试 ---');

  // 因为 checkA() 返回 false，Dart 知道结果必为 false
  // 所以 checkB() 永远不会被调用
  if (checkA() && checkB()) {
    print('通过');
  } else {
    print('失败');
  }

  print('--- 结束测试 ---');
}
