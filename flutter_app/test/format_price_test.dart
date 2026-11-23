import 'package:cryptota/chart/painters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ordinary prices are unchanged', () {
    expect(formatPrice(61285), '61,285.00');
    expect(formatPrice(0.998697), '0.998697');
    expect(formatPrice(0.5), '0.5');
    expect(formatPrice(0), '0.0');
  });

  test('tiny prices keep their significant digits', () {
    expect(formatPrice(3.58e-6), '0.00000358');
    expect(formatPrice(3.00555e-7), '0.0000003006');
    expect(formatPrice(5.853e-11), '5.853e-11');
    expect(formatPrice(-5.853e-11), '-5.853e-11');
  });

  test('axis ticks switch to scientific notation for tiny steps', () {
    expect(formatAxisTick(5.85e-11, 1e-12, 10), '5.85e-11');
    expect(formatAxisTick(1720, 2, 0), '1,720');
    expect(formatAxisTick(0.9986, 0.0002, 4), '0.9986');
  });
}
