#import "UZLivePush.h"
#import "UZVehicleStatus.h"
#import "UZStore.h"

#if __has_include("CarDeck-Swift.h")
#import "CarDeck-Swift.h"
#define CARDECK_HAS_LIVE 1
#else
#define CARDECK_HAS_LIVE 0
#endif

void UZPushLiveActivity(UZVehicleStatus *s) {
#if CARDECK_HAS_LIVE
    if (!s) return;
    if (@available(iOS 16.2, *)) {
        [CarDeckLiveActivityBridge updateWithData:[UZStore shared].data
                                          online:s.online
                                     vehicleName:(s.model.length ? s.model : @"未获取")];
    }
#endif
}
