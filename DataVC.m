#import "DataVC.h"
#import "UZDesignTokens.h"
#import "UZStore.h"

// 与四标签页面同一套设计令牌：暖白底、白卡、墨色字、松绿强调。
static UIColor *DBg(void)    { return [UZColorToken background]; }
static UIColor *DCard(void)  { return [UZColorToken surface]; }
static UIColor *DText(void)  { return [UZColorToken textPrimary]; }
static UIColor *DDim(void)   { return [UZColorToken textTertiary]; }
static UIColor *DAccent(void){ return [UZColorToken brand]; }

@interface DataVC () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@end

@implementation DataVC {
    UITableView *_tb;
    UISegmentedControl *_seg;
    UISearchBar *_search;
    NSArray<NSDictionary *> *_sections;   // @{@"title":, @"rows":@[@{@"label":,@"key":,@"value":}]}
    NSString *_query;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = DBg();
    self.title = @"原始字段";

    UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
    [ap configureWithOpaqueBackground];
    ap.backgroundColor = DBg();
    ap.shadowColor = UIColor.clearColor;
    ap.titleTextAttributes = @{NSForegroundColorAttributeName: DText(),
                               NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]};
    self.navigationController.navigationBar.standardAppearance = ap;
    self.navigationController.navigationBar.scrollEdgeAppearance = ap;
    self.navigationController.navigationBar.tintColor = DAccent();
    // 作为标签页时不需要关闭；模态呈现时才给。
    if (self.presentingViewController) {
        self.navigationItem.leftBarButtonItem =
            [[UIBarButtonItem alloc] initWithTitle:@"关闭" style:UIBarButtonItemStylePlain
                                            target:self action:@selector(close)];
    }
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"复制" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(copyAll)];

    _seg = [[UISegmentedControl alloc] initWithItems:@[@"车况", @"位置", @"档案"]];
    _seg.selectedSegmentIndex = 0;
    _seg.selectedSegmentTintColor = DAccent();
    [_seg setTitleTextAttributes:@{NSForegroundColorAttributeName: DText()} forState:UIControlStateSelected];
    [_seg setTitleTextAttributes:@{NSForegroundColorAttributeName: DText()} forState:UIControlStateNormal];
    _seg.translatesAutoresizingMaskIntoConstraints = NO;
    [_seg addTarget:self action:@selector(tabChanged) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:_seg];

    _search = [UISearchBar new];
    _search.placeholder = @"搜中文解释、字段名或数值";
    _search.delegate = self;
    _search.searchBarStyle = UISearchBarStyleMinimal;
    _search.backgroundColor = UIColor.clearColor;
    _search.tintColor = [UZColorToken brand];
    _search.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_search];

    _tb = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    _tb.dataSource = self;
    _tb.delegate = self;
    _tb.backgroundColor = DBg();
    _tb.separatorColor = [UZColorToken separator];
    _tb.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_tb];

    [NSLayoutConstraint activateConstraints:@[
        [_seg.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [_seg.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [_seg.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [_search.topAnchor constraintEqualToAnchor:_seg.bottomAnchor constant:4],
        [_search.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:8],
        [_search.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-8],
        [_tb.topAnchor constraintEqualToAnchor:_search.bottomAnchor],
        [_tb.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_tb.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_tb.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(storeDidUpdate)
                                                 name:UZStoreDidUpdateNotification
                                               object:nil];
    [self reload];
}

- (void)close {
    if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil];
    else [self.navigationController popViewControllerAnimated:YES];
}

- (void)tabChanged { [self reload]; }

- (void)searchBar:(UISearchBar *)sb textDidChange:(NSString *)t {
    _query = t;
    [self reload];
}
- (void)searchBarSearchButtonClicked:(UISearchBar *)sb { [sb resignFirstResponder]; }

#pragma mark - 分类表

static NSArray<NSArray *> *DRules(void) {
    // 顺序即分组优先级；命中即归该类。顺序按「看数据的实际问题」排：
    // 先告警（有没有事），再电量续航、充电、电池、胎压，最后才车身/座舱/底盘。
    // 注意：temperature 只放在「空调与座舱」兜底，否则会把车内温度、胎温全抢到电池类。
    return @[
      @[@"故障与告警", @"alarm|fault|warning|overcharge|diagnos"],
      @[@"电量与续航", @"soc|remainpower|remainedpower|remainedoil|residual|remainingfuel|fuelleftover|consumption|kwh|batteryrange"],
      @[@"充电", @"charg|chrg|gun|dcac|acpower|recharge|electricity|reservation"],
      @[@"电池单体与热管理", @"battery|voltage|current|insulat|storage|probe|temperaturevalue|temperatureprobe|temperaturedifference"],
      @[@"胎压与胎温", @"tyre|tire"],
      @[@"车门车窗门锁", @"door|window|trunk|hood|sunroof|lock|key"],
      @[@"灯光", @"light|lamp|ndicator|beam"],
      @[@"空调与座舱", @"air|seat|defrost|environmentaltemp|vehicletemperature|temperature"],
      @[@"行驶与底盘", @"speed|shift|pedal|brake|engine|ign|drive|motor|steer|stabil|abs|mile|odometer|fuel|carmode|buckle|gear|esp|tcs|epb"],
      @[@"哨兵与辅助驾驶", @"sentry|apa|valet|fire|radar|occlusion|ohclusion"],
      @[@"定位与通信", @"gps|lat|lng|sat|signa|heading|alti|network|time|vin|carid|confcode|protocol|device|series|tenant|user|tuid|request|container|record|condition|forwardflag|sidandmid|ishistorypoi"],
    ];
}

static NSDictionary *DLabels(void) {
    static NSDictionary *d = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{
          @"socDsp": @"电量 %", @"soc": @"电量（原始）", @"chargeSoc": @"充电目标 SOC",
          @"remainedPowerMile": @"电续航 km", @"remainedOilMile": @"油续航 km",
          @"totalResidualMileage": @"综合剩余续航", @"remainPower": @"剩余电量 kWh",
          @"totalVoltage": @"电池总压 V", @"totalCurrent": @"总电流 A",
          @"insulateResistance": @"绝缘电阻", @"insulationAlarm": @"绝缘告警",
          @"fuelLeftover": @"油量（原始 0.1L）", @"remainingFuel": @"剩余燃油",
          @"fuelConsumption100km": @"百公里油耗", @"fuelConsumptionMs": @"油耗（累计）",
          @"totalOdometer": @"总里程 km", @"igniteCumulativeMileage": @"点火累计里程",
          @"igniteCumulativeOil": @"累计油耗", @"ignEcnsTot": @"累计点火次数",
          @"chargingGunConnectionState": @"充电枪连接", @"acChargeGunConnectionState": @"交流枪连接",
          @"dcDhargeGunConnectionState": @"直流枪连接", @"batteryChargeStatus": @"电池充电状态",
          @"chargeStatus": @"充电状态", @"chargeDisplayStatus": @"充电显示状态",
          @"chargeStarttime": @"充电开始", @"chargeStoptime": @"充电结束",
          @"chargeReservationStatus": @"预约充电状态", @"reservationChargeExecutionResult": @"预约执行结果",
          @"chargDeltMins": @"预计充电剩余 min", @"batteryHeatingStatus": @"电池加热",
          @"reservationBatteryHeatingProcessStatus": @"预约加热状态",
          @"batteryChargeLightStatus": @"充电指示灯",
          @"acPowerStatus": @"交流供电状态", @"acPowerExternalVal": @"外部电压 V",
          @"acPowerLimitVal": @"限流 A", @"acPowerLockStatus": @"交流锁",
          @"dcStatus": @"直流状态", @"dcacRealPower": @"实时功率 kW", @"dcacMaxPower": @"最大功率 kW",
          @"dcdcStatusAlarm": @"DCDC 告警", @"vehiclePureDeviceTypeOvercharge": @"过充",
          @"maxVoltageBattery": @"最高单体 V", @"maxVoltageBatteryNum": @"最高单体号",
          @"minVoltageBattery": @"最低单体 V", @"minVoltageBatteryNum": @"最低单体号",
          @"maxTemperatureValue": @"最高温度 ℃", @"maxTemperatureProbe": @"最高温度探针",
          @"minTemperatureValue": @"最低温度 ℃", @"minTemperatureProbe": @"最低温度探针",
          @"temperatureDifferenceAlarm": @"温差告警", @"batteryConsistencyDifferenceAlarm": @"一致性告警",
          @"socLowAlarm": @"低电量告警", @"socHighAlarm": @"高电量告警", @"socJumpAlarm": @"跳变告警",
          @"singleBatteryOverVoltageAlarm": @"单体过压", @"singleBatteryUnderVoltageAlarm": @"单体欠压",
          @"highVoltageInterlockStateAlarm": @"高压互锁", @"batteryAlarm": @"电池告警",
          @"nevChargeSystemVoltageDtoList": @"单体电压表", @"nevChargeSystemTemperatureDtoList": @"温度探头表",
          @"driverDoor": @"主驾门", @"passengerDoor": @"副驾门",
          @"leftFrontDoor": @"左前门", @"rightFrontDoor": @"右前门",
          @"leftRearDoor": @"左后门", @"rightRearDoor": @"右后门",
          @"driverDoorLock": @"主驾锁", @"passengerDoorLock": @"副驾锁",
          @"leftFrontDoorLock": @"左前锁", @"rightFrontDoorLock": @"右前锁",
          @"leftRearDoorLock": @"左后锁", @"rightRearDoorLock": @"右后锁",
          @"door": @"门", @"window": @"窗", @"sunroof": @"天窗", @"trunk": @"后备厢", @"hood": @"引擎盖",
          @"doorLockMethod": @"锁车方式", @"carLockAutomatic": @"自动落锁",
          @"keyLeaveAutomaticLock": @"离车落锁", @"keyCloseAutomaticUnlock": @"近车解锁",
          @"leftAnteriorWindowDegree": @"左前窗开度", @"rightAnteriorWindowDegree": @"右前窗开度",
          @"leftRearWindowDegree": @"左后窗开度", @"rightRearWindowDegree": @"右后窗开度",
          @"highBeam": @"远光", @"lowBeam": @"近光", @"positionLamp": @"示廓灯",
          @"frontFoglamp": @"前雾灯", @"rearFoglamp": @"后雾灯",
          @"turnLndicator": @"转向灯", @"turnLndicatorLeft": @"左转向", @"turnLndicatorRight": @"右转向",
          @"dangerousLight": @"双闪", @"followToHomeLightTime": @"伴我回家",
          @"lightSystemStatus": @"灯光系统", @"light": @"灯光",
          @"air": @"空调", @"airStatus": @"空调状态", @"airSystemStatus": @"空调系统",
          @"airConditioningSetTemperature": @"设定温度 ℃", @"airConditioningHairDirection": @"风向",
          @"airConditioningHairRatings": @"风量", @"airConditioningSetTime": @"定时",
          @"airPurifierStatus": @"净化器", @"airRecycleStatus": @"内循环", @"frontDefrosterSwitch": @"前除霜",
          @"driverSeatHeatStatus": @"主驾加热", @"passengerSeatHeatStatus": @"副驾加热",
          @"driverSeatAirStatus": @"主驾通风", @"passengerSeatAirStatus": @"副驾通风",
          @"speed": @"车速", @"vehicleSpeed": @"车速（原始）", @"shiftPosition": @"档位",
          @"shiftPositionStatus": @"档位状态", @"accPedal": @"油门", @"brakePedal": @"刹车",
          @"cutchPedal": @"离合", @"engineSpeed": @"发动机转速", @"engineStatus": @"发动机状态",
          @"engineWaterTemp": @"水温 ℃", @"engineCoolantStatus": @"冷却液",
          @"lowPowerEngineStatus": @"低压蓄电池", @"electronichandbrakeStatus": @"电子手刹",
          @"handlebrakeStatus": @"手刹", @"brakeSystemAlarm": @"制动告警", @"absStatus": @"ABS",
          @"vehicleStabilityControlSystemStatus": @"车身稳定", @"assistantSteeringStatus": @"转向助力",
          @"transmissionSystemStatus": @"变速箱", @"driveMotorData": @"电机数据",
          @"lfTyrePressure": @"左前胎压 kPa", @"rfTyrePressure": @"右前胎压 kPa",
          @"lrTyrePressure": @"左后胎压 kPa", @"rrTyrePressure": @"右后胎压 kPa",
          @"lfPressureWarning": @"左前胎压报警", @"rfPressureWarning": @"右前胎压报警",
          @"lrPressureWarning": @"左后胎压报警", @"rrPressureWarning": @"右后胎压报警",
          @"leftFrontTireTemperature": @"左前胎温 ℃", @"rightFrontTireTemperature": @"右前胎温 ℃",
          @"leftRearTireTemperature": @"左后胎温 ℃", @"rightRearTireTemperature": @"右后胎温 ℃",
          @"tyrePressureStatus": @"胎压状态", @"tireTemperatureStatus": @"胎温状态",
          @"sentryModeStatus": @"哨兵模式", @"SentryModeSensitivity": @"哨兵灵敏度",
          @"keyAlarm": @"钥匙告警", @"keyPosition": @"钥匙位置", @"valetModeStatus": @"代客模式",
          @"keylessEntryStartSystemStatus": @"无钥匙系统",
          @"soundPromptForSuccessfulOcclusion": @"锁车提示音",
          @"reverseRadarStatus": @"倒车雷达", @"fireStatus": @"火灾告警",
          @"apaProcessInfo": @"自动泊车", @"APAHZPNotice": @"泊车提示",
          @"driveMotorFaultCodes": @"电机故障码", @"driveMotorFaultCount": @"电机故障数",
          @"engineFaultCodes": @"发动机故障码", @"engineFaultCount": @"发动机故障数",
          @"otherFaultCodes": @"其他故障码", @"otherFaultCount": @"其他故障数",
          @"maxAlarmLevel": @"最高告警等级",
          @"rechargeableStorageDevicesFaultCodes": @"电池故障码",
          @"rechargeableStorageDevicesFaultCount": @"电池故障数",
          @"rechargeableStorageDeviceMismatchAlarm": @"电池不匹配告警",
          @"lat": @"纬度", @"lng": @"经度", @"gpsTime": @"GPS 时间", @"satNum": @"卫星数",
          @"signaIntensity": @"信号 dBm", @"heading": @"航向", @"alti": @"海拔",
          @"isValidGps": @"GPS 有效", @"validGps": @"GPS 有效（原始）", @"forwardFlag": @"行驶方向",
          @"networkType": @"网络类型", @"powerLineStatus": @"电源线",
          @"lastUpdatedTime": @"服务端刷新", @"deviceTime": @"车机时间", @"serverTime": @"服务器时间",
          @"recordTime": @"记录时间", @"lastLoginTime": @"最后登录",
          @"vin": @"VIN", @"carId": @"carId", @"carConfCode": @"配置码", @"seriesCode": @"车系",
          @"protocolVer": @"协议版本", @"deviceType": @"设备类型", @"carStatus": @"车辆状态",
          @"carMode": @"车辆模式", @"environmentalTemp": @"环境温度 ℃", @"vehicleTemperature": @"车内温度 ℃",
          @"batteryVoltage": @"12V 电压 V", @"batteryVoltageError": @"12V 电压异常",
          @"currentElectricity": @"当前电价",
          @"accStatus": @"巡航状态", @"airbagSystemStatus": @"气囊系统", @"bcmStatus": @"车身控制器",
          @"brakeFluidStatus": @"制动液", @"conditionidle": @"怠速条件", @"containerName": @"容器名",
          @"dangerousLightStatus": @"双闪状态", @"dcdcTemperatureAlarm": @"DCDC 温度告警",
          @"diverWindow": @"主驾窗", @"driveMotorControllerTemperatureAlarm": @"电机控制器温度告警",
          @"driveMotorNum": @"电机编号", @"driveMotorTemperatureAlarm": @"电机温度告警",
          @"driverBuckleSwitch": @"主驾安全带", @"engineFuelCutOffFlag": @"断油标志",
          @"engineSystemStatus": @"发动机系统", @"ignitionTime": @"点火时间", @"isHistoryPoi": @"历史点标记",
          @"lcdalStatus": @"左前门锁状态", @"lcdarStatus": @"右前门锁状态",
          @"leftFrontDoorStatus": @"左前门状态", @"leftFrontDoorrWindow": @"左前窗（原始）",
          @"leftRearDoorStatus": @"左后门状态", @"leftRearDoorrWindow": @"左后窗（原始）",
          @"leftRearWindow": @"左后窗", @"machineOilStatus": @"机油状态",
          @"maxTemperatureSubSystemNum": @"最高温子系统号", @"maxVoltageBatterySubSystemNum": @"最高压子系统号",
          @"minTemperatureSubSystemNum": @"最低温子系统号", @"minVoltageBatterySubSystemNum": @"最低压子系统号",
          @"passengerBuckleSwitch": @"副驾安全带", @"passengerWindow": @"副驾窗",
          @"powerStatusFeedBack": @"电源状态回馈", @"requestId": @"请求 ID",
          @"rightFrontDoorStatus": @"右前门状态", @"rightFrontDoorrWindow": @"右前窗（原始）",
          @"rightRearDoorStatus": @"右后门状态", @"rightRearWindow": @"右后窗",
          @"sidAndMid": @"会话 ID", @"status": @"状态码", @"tenantId": @"租户 ID",
          @"terminalTime": @"终端时间", @"tuid": @"用户令牌 ID", @"userId": @"用户 ID",
          @"vehicleStorageDeviceOvervoltageAlarm": @"电池过压告警",
          @"vehicleStorageDeviceUndervoltageAlarm": @"电池欠压告警",

        };
    });
    return d;
}

- (NSString *)groupOf:(NSString *)key {
    for (NSArray *rule in DRules()) {
        if ([key rangeOfString:rule[1] options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].location != NSNotFound)
            return rule[0];
    }
    return @"其他字段";
}
- (NSString *)fmt:(id)v {
    if (!v || v == NSNull.null) return @"—";
    if ([v isKindOfClass:NSNumber.class]) {
        double d = [v doubleValue];
        if (d == floor(d) && fabs(d) < 1e15) return [NSString stringWithFormat:@"%.0f", d];
        return [NSString stringWithFormat:@"%.4g", d];
    }
    if ([v isKindOfClass:NSArray.class]) {
        NSArray *a = v;
        BOOL numeric = a.count > 0;
        double sum = 0, mn = 1e18, mx = -1e18;
        for (id x in a) {
            if (![x isKindOfClass:NSNumber.class]) { numeric = NO; break; }
            double d = [x doubleValue];
            sum += d; mn = MIN(mn, d); mx = MAX(mx, d);
        }
        if (numeric && a.count > 6) {
            return [NSString stringWithFormat:@"%lu 项：%.4g ~ %.4g，均值 %.4g",
                    (unsigned long)a.count, mn, mx, sum / a.count];
        }
        if (numeric) {
            NSMutableArray *s = [NSMutableArray array];
            for (id x in a) [s addObject:[self fmt:x]];
            return [s componentsJoinedByString:@" / "];
        }
        NSData *d = [NSJSONSerialization dataWithJSONObject:a options:0 error:NULL];
        return d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : [a description];
    }
    if ([v isKindOfClass:NSDictionary.class]) {
        NSData *d = [NSJSONSerialization dataWithJSONObject:v options:0 error:NULL];
        return d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : [v description];
    }
    return [v description];
}

- (NSDictionary *)source {
    UZStore *store = [UZStore shared];
    if (_seg.selectedSegmentIndex == 1) return self.loc ?: store.loc ?: @{};
    if (_seg.selectedSegmentIndex == 2) return self.detail ?: store.detail ?: @{};
    return self.data ?: store.data ?: @{};
}

- (void)storeDidUpdate {
    if (!self.isViewLoaded) return;
    [self reload];
}

- (void)reload {
    NSDictionary *src = [self source];
    NSMutableDictionary *byGroup = [NSMutableDictionary dictionary];
    NSMutableArray *order = [NSMutableArray array];

    for (NSString *key in [src.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
        NSString *g = [self groupOf:key];
        if (!byGroup[g]) { byGroup[g] = [NSMutableArray array]; [order addObject:g]; }
        NSString *label = DLabels()[key] ?: @"";
        [byGroup[g] addObject:@{@"label": label, @"key": key, @"value": [self fmt:src[key]]}];
    }

    // 组顺序按规则顺序，其他字段垫底
    NSMutableArray *titles = [NSMutableArray array];
    for (NSArray *rule in DRules()) if (byGroup[rule[0]]) [titles addObject:rule[0]];
    if (byGroup[@"其他字段"]) [titles addObject:@"其他字段"];

    NSMutableArray *out = [NSMutableArray array];
    for (NSString *t in titles) {
        NSArray *rows = byGroup[t];
        if (_query.length) {
            NSMutableArray *f = [NSMutableArray array];
            for (NSDictionary *r in rows) {
                NSString *hay = [NSString stringWithFormat:@"%@ %@ %@", r[@"label"], r[@"key"], r[@"value"]];
                if ([hay rangeOfString:_query options:NSCaseInsensitiveSearch].location != NSNotFound) [f addObject:r];
            }
            rows = f;
            if (!rows.count) continue;
        }
        [out addObject:@{@"title": [NSString stringWithFormat:@"%@（%lu）", t, (unsigned long)rows.count],
                         @"rows": rows}];
    }
    _sections = out;
    if (!out.count) {
        UILabel *l = [UILabel new];
        l.text = _query.length ? @"没有匹配的字段" : @"还没有数据\n回首页拉取一次再进来";
        l.numberOfLines = 0;
        l.textAlignment = NSTextAlignmentCenter;
        l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
        l.textColor = DDim();
        l.frame = CGRectMake(0, 0, self.view.bounds.size.width, 160);
        _tb.backgroundView = l;
    } else {
        _tb.backgroundView = nil;
    }
    [_tb reloadData];
}

#pragma mark - 表格

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return _sections.count; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return [_sections[s][@"rows"] count];
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return _sections[s][@"title"];
}

- (UIView *)tableView:(UITableView *)tv viewForHeaderInSection:(NSInteger)s {
    UILabel *l = [UILabel new];
    l.text = [NSString stringWithFormat:@"  %@", _sections[s][@"title"]];
    l.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    l.textColor = DDim();
    return l;
}

- (CGFloat)tableView:(UITableView *)tv heightForHeaderInSection:(NSInteger)s { return 34; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"raw";
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.backgroundColor = DCard();
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightRegular];
        cell.textLabel.textColor = DText();
        cell.detailTextLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightRegular];
        cell.detailTextLabel.textColor = DDim();
        cell.detailTextLabel.numberOfLines = 1;
    }
    NSDictionary *r = _sections[ip.section][@"rows"][ip.row];
    NSString *label = r[@"label"];
    cell.textLabel.text = label.length ? label : r[@"key"];
    cell.detailTextLabel.text = label.length ? r[@"key"] : @"";
    cell.accessoryView = [self valueLabel:r[@"value"]];
    return cell;
}

- (UIView *)valueLabel:(NSString *)v {
    UILabel *l = [UILabel new];
    l.text = v;
    l.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightRegular];
    l.textColor = DText();
    l.textAlignment = NSTextAlignmentRight;
    l.numberOfLines = 2;
    l.lineBreakMode = NSLineBreakByTruncatingMiddle;
    CGSize max = CGSizeMake(self.view.bounds.size.width * 0.52, 44);
    CGSize sz = [l sizeThatFits:max];
    l.frame = CGRectMake(0, 0, MAX(60, MIN(sz.width + 4, max.width)), 40);
    return l;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *r = _sections[ip.section][@"rows"][ip.row];
    UIPasteboard.generalPasteboard.string =
        [NSString stringWithFormat:@"%@ = %@", r[@"key"], r[@"value"]];
    UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [g impactOccurred];
}

#pragma mark - 复制全部

- (void)copyAll {
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    if (self.data) all[@"car_data"] = self.data;
    if (self.loc) all[@"location"] = self.loc;
    if (self.detail) all[@"detail"] = self.detail;
    if (!all.count) {
        [self toast:@"还没有数据，先回首页拉一次"];
        return;
    }
    NSData *d = [NSJSONSerialization dataWithJSONObject:all
                                                options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                                  error:NULL];
    if (!d) { [self toast:@"序列化失败"]; return; }
    UIPasteboard.generalPasteboard.string = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    [self toast:[NSString stringWithFormat:@"已复制 %lu 个字段的 JSON",
                 (unsigned long)(self.data.count + self.loc.count + self.detail.count)]];
}

- (void)toast:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:msg
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:a animated:YES completion:^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [a dismissViewControllerAnimated:YES completion:nil]; });
    }];
}

@end
