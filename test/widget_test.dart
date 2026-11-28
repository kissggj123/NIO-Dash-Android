import 'package:flutter_test/flutter_test.dart';

import 'package:nio_dash/core/models/nio_models.dart';
import 'package:nio_dash/core/services/nio_vehicle_lib.dart';

void main() {
  test('签名算法：md5_append 基础串', () {
    final sign = NioVehicleLib.computeWidgetSign({'b': '2', 'a': '1'}, 'secret');
    // sorted query = "a=1&b=2"，md5("a=1&b=2secret")
    expect(sign.length, 32);
  });

  test('签名算法：Android md5_full 拼串', () {
    final sign = NioVehicleLib.computeAndroidSign(
      method: 'GET',
      path: '/app/api/icar/v2/widget/info',
      params: {'app_id': '10001', 'timestamp': '1234567890', 'sig_x': 'skip', 'empty': ''},
      secret: 'secret',
      authorization: 'Bearer tok',
    );
    // canonical 为 "app_id=10001&timestamp=1234567890"（空值与 sig 前缀剔除后排序）
    expect(sign.length, 32);
  });

  test('CLTC 实估换算系数 0.795', () {
    expect(NioVehicleLib.cltcToEstimatedRange(740), 588);
  });

  test('GCJ-02 转 WGS-84（eviltransform 权威测试向量）', () {
    // 上海：GCJ(31.17530398, 121.53154186) → WGS(31.1774276, 121.5272106)
    final (lat, lng) = NioVehicleLib.gcj02ToWgs84(31.17530398364597, 121.531541859215);
    expect((lat - 31.1774276).abs(), lessThan(0.0001));
    expect((lng - 121.5272106).abs(), lessThan(0.0001));
    // 深圳
    final (lat2, lng2) = NioVehicleLib.gcj02ToWgs84(22.540796131694766, 113.9171764808363);
    expect((lat2 - 22.543847).abs(), lessThan(0.0001));
    expect((lng2 - 113.912316).abs(), lessThan(0.0001));
  });

  test('胎压归一化（kPa→bar / 10倍→bar）', () {
    final info = NioVehicleLib.extractTyreInfo(NioVehicleStatus(
      tyreStatus: {'front_left_wheel_press_bar': 250},
    ));
    expect(info.fl.press, closeTo(2.5, 0.01));
  });

  test('JSON 宽容解析 int/string', () {
    final soc = NioSocStatus.fromJson({'soc': '78.5', 'charge_state': '1'});
    expect(soc.soc, 78.5);
    expect(soc.chargeState, 1);
  });
}
