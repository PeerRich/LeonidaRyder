// CoreBluetooth, reduced to a list of events that Blood polls as tab-separated text. What to connect
// to, subscribe to and write is decided in Blood.
//
// What happens is also written to this Mac's log, without names of devices nearby and without what they say:
//   log show --last 1h --predicate 'subsystem == "com.peerrich.LeonidaRyder"'
#import <AppKit/AppKit.h>
#import <CoreBluetooth/CoreBluetooth.h>
#import <os/log.h>
#include <stdint.h>

#define LOG(...) os_log(os_log_create("com.peerrich.LeonidaRyder", "bluetooth"), __VA_ARGS__)

@interface Radio : NSObject <CBCentralManagerDelegate, CBPeripheralDelegate>
@end

static Radio *radio;
static CBCentralManager *central;
static dispatch_queue_t queue;
static NSMutableArray<NSString *> *events;
static NSMutableArray<CBPeripheral *> *devices;
static NSMutableArray<CBCharacteristic *> *values;
static BOOL scanning, heard;
static NSString *last_look;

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
    LOG("search %{public}s", scanning ? "on" : "off");
    if (scanning) [central scanForPeripheralsWithServices:nil options:@{CBCentralManagerScanOptionAllowDuplicatesKey: @NO}];
    else [central stopScan];
}

// `source` is "ad" for a device that advertises itself, "connected" for one that some app on this Mac is
// connected to, and "known" for one that macOS remembers but that may be far away.
static void found(CBPeripheral *p, NSNumber *rssi, NSString *name, NSArray<NSString *> *services, NSString *source) {
    say([NSString stringWithFormat:@"found\t%lu\t%@\t%@\t%@\t%@\t%@", (unsigned long)device_id(p), rssi ?: @"", clean(name),
                                   [services componentsJoinedByString:@","], p.identifier.UUIDString, source]);
}

@implementation Radio
- (void)centralManagerDidUpdateState:(CBCentralManager *)c {
    BOOL restricted = CBManager.authorization == CBManagerAuthorizationRestricted;
    LOG("radio state %ld, permission %ld", (long)c.state, (long)CBManager.authorization);
    last_look = nil;
    say([NSString stringWithFormat:@"state\t%ld\t%d", (long)c.state, restricted]);
    scan_now();
}
- (void)centralManager:(CBCentralManager *)c didDiscoverPeripheral:(CBPeripheral *)p advertisementData:(NSDictionary *)ad RSSI:(NSNumber *)rssi {
    NSMutableArray *services = [NSMutableArray new];
    for (CBUUID *u in ad[CBAdvertisementDataServiceUUIDsKey]) [services addObject:u.UUIDString];
    found(p, rssi, ad[CBAdvertisementDataLocalNameKey] ?: p.name, services, @"ad");
}
- (void)centralManager:(CBCentralManager *)c didConnectPeripheral:(CBPeripheral *)p {
    LOG("device %lu connected", (unsigned long)device_id(p));
    heard = NO;
    say([NSString stringWithFormat:@"connected\t%lu", (unsigned long)device_id(p)]);
    p.delegate = self;
    [p discoverServices:nil];
}
- (void)centralManager:(CBCentralManager *)c didFailToConnectPeripheral:(CBPeripheral *)p error:(NSError *)e {
    LOG("device %lu could not connect: %{public}@", (unsigned long)device_id(p), e);
    say([NSString stringWithFormat:@"disconnected\t%lu\t%@", (unsigned long)device_id(p), clean(e.localizedDescription)]);
}
- (void)centralManager:(CBCentralManager *)c didDisconnectPeripheral:(CBPeripheral *)p error:(NSError *)e {
    LOG("device %lu disconnected: %{public}@", (unsigned long)device_id(p), e);
    say([NSString stringWithFormat:@"disconnected\t%lu\t%@", (unsigned long)device_id(p), clean(e.localizedDescription)]);
}
- (void)peripheral:(CBPeripheral *)p didDiscoverServices:(NSError *)e {
    LOG("device %lu has %lu services: %{public}@", (unsigned long)device_id(p), (unsigned long)p.services.count, e);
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
    if (!heard) LOG("first value, from %{public}@", v.UUID.UUIDString);
    heard = YES;
    NSMutableString *hex = [NSMutableString new];
    const uint8_t *b = v.value.bytes;
    for (NSUInteger i = 0; i < v.value.length; i++) [hex appendFormat:@"%02X", b[i]];
    say([NSString stringWithFormat:@"value\t%lu\t%@", (unsigned long)value_id(v), hex]);
}
- (void)peripheral:(CBPeripheral *)p didUpdateNotificationStateForCharacteristic:(CBCharacteristic *)v error:(NSError *)e {
    LOG("%{public}@ notifications %d: %{public}@", v.UUID.UUIDString, v.isNotifying, e);
    say([NSString stringWithFormat:@"notify\t%lu\t%d\t%@", (unsigned long)value_id(v), v.isNotifying, clean(e.localizedDescription)]);
}
@end

// The first call asks the user for permission.
void lr_ble_scan(bool on) {
    if (!radio) {
        LOG("starting, permission %ld", (long)CBManager.authorization);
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

static NSString *text_of(const uint8_t *s, size_t n) {
    return [[NSString alloc] initWithBytes:s length:n encoding:NSUTF8StringEncoding] ?: @"";
}

// Looks for devices that a search cannot find, because a connected device usually stops advertising: those with
// one of the `services` (comma separated) that this Mac is connected to, and the one with the identifier `id`.
void lr_ble_look(const uint8_t *services, size_t services_n, const uint8_t *id, size_t id_n) {
    NSArray<NSString *> *wanted = [text_of(services, services_n) componentsSeparatedByString:@","];
    NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:text_of(id, id_n)];
    if (radio) dispatch_async(queue, ^{
        if (central.state != CBManagerStatePoweredOn) return;
        NSMutableArray<CBPeripheral *> *here = [NSMutableArray new];
        NSMutableArray<NSMutableArray<NSString *> *> *offers = [NSMutableArray new];
        for (NSString *s in wanted) {
            for (CBPeripheral *p in [central retrieveConnectedPeripheralsWithServices:@[[CBUUID UUIDWithString:s]]]) {
                NSUInteger i = [here indexOfObject:p];
                if (i == NSNotFound) { i = here.count; [here addObject:p]; [offers addObject:[NSMutableArray new]]; }
                [offers[i] addObject:s];
            }
        }
        NSArray<CBPeripheral *> *known = uuid ? [central retrievePeripheralsWithIdentifiers:@[uuid]] : @[];
        for (CBPeripheral *p in known) if (![here containsObject:p]) found(p, nil, p.name, @[], @"known");
        for (NSUInteger i = 0; i < here.count; i++) found(here[i], nil, here[i].name, offers[i], @"connected");
        NSString *look = [NSString stringWithFormat:@"%lu connected to this Mac, remembered bike %s", (unsigned long)here.count,
                                                    !uuid ? "has no identifier" : known.count ? "known" : "unknown"];
        if (![look isEqualToString:last_look]) LOG("look: %{public}@", look);
        last_look = look;
    });
}

// Opens System Settings where Bluetooth is allowed for apps, or where it is turned on.
void lr_ble_settings(bool permission) {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:permission ? @"x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth"
                                                                        : @"x-apple.systempreferences:com.apple.BluetoothSettings"]];
}

// Turning it off lets go of this app's own connection only; other apps keep theirs.
void lr_ble_connect(uint32_t device, bool on) {
    if (radio) dispatch_async(queue, ^{
        if (device >= devices.count) return;
        LOG("%{public}s device %u", on ? "connect to" : "let go of", device);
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
