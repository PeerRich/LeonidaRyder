// Runs the Bluetooth shim on a stand-in radio: a bike that another app is connected to and that does not advertise.
#include "../shim/bluetooth.m"

static NSUUID *bike_uuid;

@interface FakeBike : NSObject
@property NSString *name;
@property NSUUID *identifier;
@property(weak) id delegate;
@property BOOL asked;
@end
@implementation FakeBike
- (void)discoverServices:(id)all { self.asked = YES; }
@end

@interface FakeRadio : NSObject
@property CBManagerState state;
@property FakeBike *bike;
@property BOOL taken; // Another app on this Mac is connected.
@property int cancelled;
@end
@implementation FakeRadio
- (void)scanForPeripheralsWithServices:(id)s options:(id)o {}
- (void)stopScan {}
- (NSArray *)retrieveConnectedPeripheralsWithServices:(NSArray<CBUUID *> *)s {
    BOOL has = [s containsObject:[CBUUID UUIDWithString:@"1826"]] || [s containsObject:[CBUUID UUIDWithString:@"180A"]];
    return self.taken && has ? @[self.bike] : @[];
}
- (NSArray *)retrievePeripheralsWithIdentifiers:(NSArray<NSUUID *> *)ids { return [ids containsObject:bike_uuid] ? @[self.bike] : @[]; }
- (void)connectPeripheral:(id)p options:(id)o { [radio centralManager:(id)self didConnectPeripheral:p]; }
- (void)cancelPeripheralConnection:(id)p { self.cancelled++; }
@end

static int bad;

static void expect(NSString *what, NSArray<NSString *> *lines) {
    dispatch_sync(queue, ^{});
    NSMutableArray *got = [NSMutableArray new];
    uint8_t b[4096];
    for (uint64_t n; (n = lr_ble_next(b, sizeof b));) [got addObject:text_of(b, n)];
    BOOL same = [got isEqualToArray:lines];
    printf("%s: %s\n", what.UTF8String, same ? "ok" : [NSString stringWithFormat:@"FAILED\n got %@\n not %@", got, lines].UTF8String);
    if (!same) bad = 1;
}

static void look(const char *id) {
    const char *all = "1826,1816,FFF0,180D,1818,180A,180F,1800,1801";
    lr_ble_look((const uint8_t *)all, strlen(all), (const uint8_t *)id, strlen(id));
}

int main(void) {
    @autoreleasepool {
        bike_uuid = [NSUUID UUID];
        const char *text = bike_uuid.UUIDString.UTF8String;
        FakeRadio *f = [FakeRadio new];
        f.bike = [FakeBike new];
        f.bike.name = @"Sport01-8374";
        f.bike.identifier = bike_uuid;
        radio = [Radio new];
        events = [NSMutableArray new];
        devices = [NSMutableArray new];
        values = [NSMutableArray new];
        queue = dispatch_queue_create("check", NULL);
        central = (CBCentralManager *)(NSObject *)f;
        look(text);
        expect(@"Nothing while the radio is off", @[]);
        f.state = CBManagerStatePoweredOn;
        lr_ble_scan(true);
        look("");
        expect(@"A bike that is away is not found by a name alone", @[]);
        look(text);
        expect(@"By its identifier it is", @[[NSString stringWithFormat:@"found\t0\t\tSport01-8374\t\t%s\tknown", text]]);
        f.taken = YES;
        look("");
        NSString *taken = [NSString stringWithFormat:@"found\t0\t\tSport01-8374\t1826,180A\t%s\tconnected", text];
        expect(@"Connected to another app it is found without an identifier", @[taken]);
        look(text);
        expect(@"Both ways it is reported once", @[taken]);
        lr_ble_connect(0, true);
        expect(@"This app connects too", @[@"connected\t0"]);
        if (f.cancelled || !f.bike.asked) { puts("FAILED: did not ask for services, or cancelled a connection"); bad = 1; }
        look("nonsense");
        expect(@"An odd identifier does no harm", @[taken]);
        puts(bad ? "FAILED" : "ok");
    }
    return bad;
}
