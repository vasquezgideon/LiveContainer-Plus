
// LiveContainer Plus: an add-on can't link against the app, so the app's background is asked for by name
@interface NSUserDefaults(LCPlus)
+ (NSUserDefaults *)lcSharedDefaults;
@end

NSUserDefaults *LCPlusSharedDefaults(void) {
    return [NSUserDefaults lcSharedDefaults];
}

UIView *LCPlusMakeHostBackground(void) {
    Class provider = objc_getClass("LCPlusBackgroundProvider");
    SEL make = sel_registerName("makeView");
    if (![provider respondsToSelector:make]) return [UIView new];
    return ((UIView *(*)(Class, SEL))objc_msgSend)(provider, make);
}
