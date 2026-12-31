// CoreBluetooth, reduced to a list of events that Blood polls as tab-separated text. What to connect
// to, subscribe to and write is decided in Blood.
#import <CoreBluetooth/CoreBluetooth.h>
#include <stdint.h>

@interface Radio : NSObject <CBCentralManagerDelegate, CBPeripheralDelegate>
@end

static Radio *radio;
static CBCentralManager *central;
static dispatch_queue_t queue;
static NSMutableArray<NSString *> *events;
static NSMutableArray<CBPeripheral *> *devices;
static NSMutableArray<CBCharacteristic *> *values;
static BOOL scanning;

static NSString *clean(NSString *s) {
    return [[s ?: @"" componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@" "];
}

static void say(NSString *line) {
    @synchronized(events) {
        // Nobody is listening any more; do not grow without end.
        if (events.count > 5000) [events removeObjectsInRange:NSMakeRange(0, 1000)];
        [events addObject:line];
    }
}

static NSUInteger device_id(CBPeripheral *p) {
    NSUInteger i = [devices indexOfObject:p];
    if (i == NSNotFound) {
        [devices addObject:p];
        i = devices.count - 1;
    }
    return i;
}

static NSUInteger value_id(CBCharacteristic *c) {
    NSUInteger i = [values indexOfObjectIdenticalTo:c];
    if (i == NSNotFound) {
        [values addObject:c];
        i = values.count - 1;
    }
    return i;
}

static void scan_now(void) {
    if (central.state != CBManagerStatePoweredOn) return;
    if (scanning) [central scanForPeripheralsWithServices:nil options:@{CBCentralManagerScanOptionAllowDuplicatesKey: @NO}];
    else [central stopScan];
}

@implementation Radio
- (void)centralManagerDidUpdateState:(CBCentralManager *)c {
    say([NSString stringWithFormat:@"state\t%ld", (long)c.state]);
    scan_now();
}
- (void)centralManager:(CBCentralManager *)c didDiscoverPeripheral:(CBPeripheral *)p advertisementData:(NSDictionary *)ad RSSI:(NSNumber *)rssi {
    NSMutableArray *services = [NSMutableArray new];
    for (CBUUID *u in ad[CBAdvertisementDataServiceUUIDsKey]) [services addObject:u.UUIDString];
    NSString *name = ad[CBAdvertisementDataLocalNameKey] ?: p.name;
    say([NSString stringWithFormat:@"found\t%lu\t%@\t%@\t%@", (unsigned long)device_id(p), rssi, clean(name), [services componentsJoinedByString:@","]]);
}
- (void)centralManager:(CBCentralManager *)c didConnectPeripheral:(CBPeripheral *)p {
    say([NSString stringWithFormat:@"connected\t%lu", (unsigned long)device_id(p)]);
    p.delegate = self;
    [p discoverServices:nil];
}
- (void)centralManager:(CBCentralManager *)c didFailToConnectPeripheral:(CBPeripheral *)p error:(NSError *)e {
    say([NSString stringWithFormat:@"disconnected\t%lu\t%@", (unsigned long)device_id(p), clean(e.localizedDescription)]);
}
- (void)centralManager:(CBCentralManager *)c didDisconnectPeripheral:(CBPeripheral *)p error:(NSError *)e {
    say([NSString stringWithFormat:@"disconnected\t%lu\t%@", (unsigned long)device_id(p), clean(e.localizedDescription)]);
}
- (void)peripheral:(CBPeripheral *)p didDiscoverServices:(NSError *)e {
    for (CBService *s in p.services) [p discoverCharacteristics:nil forService:s];
}
- (void)peripheral:(CBPeripheral *)p didDiscoverCharacteristicsForService:(CBService *)s error:(NSError *)e {
    if (!s.characteristics.count) say([NSString stringWithFormat:@"service\t%lu\t%@", (unsigned long)device_id(p), s.UUID.UUIDString]);
    for (CBCharacteristic *v in s.characteristics) {
        say([NSString stringWithFormat:@"char\t%lu\t%lu\t%@\t%@\t%lu", (unsigned long)device_id(p), (unsigned long)value_id(v),
                                       s.UUID.UUIDString, v.UUID.UUIDString, (unsigned long)v.properties]);
    }
}
- (void)peripheral:(CBPeripheral *)p didUpdateValueForCharacteristic:(CBCharacteristic *)v error:(NSError *)e {
    if (e) return;
    NSMutableString *hex = [NSMutableString new];
    const uint8_t *b = v.value.bytes;
    for (NSUInteger i = 0; i < v.value.length; i++) [hex appendFormat:@"%02X", b[i]];
    say([NSString stringWithFormat:@"value\t%lu\t%@", (unsigned long)value_id(v), hex]);
}
- (void)peripheral:(CBPeripheral *)p didUpdateNotificationStateForCharacteristic:(CBCharacteristic *)v error:(NSError *)e {
    say([NSString stringWithFormat:@"notify\t%lu\t%d\t%@", (unsigned long)value_id(v), v.isNotifying, clean(e.localizedDescription)]);
}
@end

// The first call asks the user for permission.
void lr_ble_scan(bool on) {
    if (!radio) {
        radio = [Radio new];
        events = [NSMutableArray new];
        devices = [NSMutableArray new];
        values = [NSMutableArray new];
        queue = dispatch_queue_create("com.peerrich.LeonidaRyder.bluetooth", NULL);
        central = [[CBCentralManager alloc] initWithDelegate:radio queue:queue];
    }
    dispatch_async(queue, ^{
        scanning = on;
        scan_now();
    });
}

void lr_ble_connect(uint32_t device, bool on) {
    if (radio) dispatch_async(queue, ^{
        if (device >= devices.count) return;
        if (on) [central connectPeripheral:devices[device] options:nil];
        else [central cancelPeripheralConnection:devices[device]];
    });
}

void lr_ble_notify(uint32_t value, bool on) {
    if (radio) dispatch_async(queue, ^{
        if (value < values.count) [values[value].service.peripheral setNotifyValue:on forCharacteristic:values[value]];
    });
}

void lr_ble_read(uint32_t value) {
    if (radio) dispatch_async(queue, ^{
        if (value < values.count) [values[value].service.peripheral readValueForCharacteristic:values[value]];
    });
}

void lr_ble_write(uint32_t value, const uint8_t *data, size_t n) {
    NSData *d = [NSData dataWithBytes:data length:n];
    if (radio) dispatch_async(queue, ^{
        if (value >= values.count) return;
        CBCharacteristic *v = values[value];
        BOOL quick = (v.properties & CBCharacteristicPropertyWriteWithoutResponse) != 0;
        [v.service.peripheral writeValue:d forCharacteristic:v type:quick ? CBCharacteristicWriteWithoutResponse : CBCharacteristicWriteWithResponse];
    });
}

// Copies the next event into `out` and returns its length, 0 if there is none.
uint64_t lr_ble_next(uint8_t *out, size_t max) {
    if (!events) return 0;
    @autoreleasepool {
        NSData *d = nil;
        @synchronized(events) {
            if (events.count == 0) return 0;
            d = [events[0] dataUsingEncoding:NSUTF8StringEncoding];
            [events removeObjectAtIndex:0];
        }
        size_t n = MIN(max, d.length);
        memcpy(out, d.bytes, n);
        return n;
    }
}
