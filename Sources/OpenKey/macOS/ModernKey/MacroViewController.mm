//
//  MacroViewController.mm
//  OpenKey
//
//  Created by Tuyen on 8/4/19.
//  Copyright © 2019 Tuyen Mai. All rights reserved.
//

#import "MacroViewController.h"
#include "Engine.h"

#define MACRO_ADD_TEXT @"Thêm"
#define MACRO_EDIT_TEXT @"Sửa"

@interface MacroViewController ()

@end

@implementation MacroViewController{
    vector<vector<Uint32>> keys;
    vector<string> macroText;
    vector<string> macroContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    
    self.macroName.delegate = self;
    self.macroContent.delegate = self;
    
    self.AutoCapsMacro.state = vAutoCapsMacro ? NSControlStateValueOn : NSControlStateValueOff;
    self.MergeAndClean.state = NSControlStateValueOn;
    
    //load data
    getAllMacro(keys, macroText, macroContent);
}

-(void)saveAndReload {
    getAllMacro(keys, macroText, macroContent);
    [self.tableView reloadData];
    
    vector<Byte> macroData;
    getMacroSaveData(macroData);
    NSData* _data = [NSData dataWithBytes:macroData.data() length:macroData.size()];
    NSUserDefaults *prefs = [NSUserDefaults standardUserDefaults];
    [prefs setObject:_data forKey:@"macroData"];
    [self.buttonAdd setTitle:MACRO_ADD_TEXT];
}

- (IBAction)onDeleteMacro:(id)sender {
    if ([[self.macroName stringValue] compare:@""] == 0) {
        [self showMessage:@"Bạn hãy chọn từ cần xoá!"];
        return;
    }
    string text = [[self.macroName stringValue] UTF8String];
    if (deleteMacro(text)) {
        [self saveAndReload];
        self.macroName.stringValue = @"";
        self.macroContent.stringValue = @"";
        [self.macroName becomeFirstResponder];
    }
}

- (IBAction)onAddMacro:(id)sender {
    if ([[self.macroName stringValue] compare:@""] == 0 || [[self.macroContent stringValue] compare:@""] == 0) {
        [self showMessage:@"Bạn hãy nhập từ cần gõ tắt!"];
        return;
    }
    
    string text = [[self.macroName stringValue] UTF8String];
    string content = [[self.macroContent stringValue] UTF8String];

    addMacro(text, content);
    self.macroName.stringValue = @"";
    self.macroContent.stringValue = @"";
    [self.macroName becomeFirstResponder];
    [self saveAndReload];
}

- (IBAction)onLoadFromFile:(id)sender {
    NSOpenPanel* openPanel = [NSOpenPanel openPanel];
    [openPanel setMessage:@"Chọn file dữ liệu gõ tắt"];
    [openPanel setCanChooseFiles:YES];
    [openPanel setAllowsMultipleSelection:NO];
    [openPanel setCanChooseDirectories:NO];
    [openPanel setAllowedFileTypes:[NSArray arrayWithObjects:@"txt", nil]];
    [openPanel setExtensionHidden:NO];
    [openPanel setNameFieldStringValue:@"OpenKeyMacro"];
    [openPanel makeKeyAndOrderFront:nil];
    [openPanel setLevel:NSStatusWindowLevel];
    if ([openPanel runModal] == NSModalResponseOK ) {
        NSAlert* alert = [[NSAlert alloc] init];
        [alert setInformativeText:@"Bạn có muốn giữ lại các dữ liệu hiện tại không?"];
        [alert addButtonWithTitle:@"Có"];
        [alert addButtonWithTitle:@"Không"];
        [alert setMessageText:@"Dữ liệu gõ tắt"];
        [alert setAlertStyle:NSCriticalAlertStyle];
        [alert beginSheetModalForWindow:self.view.window completionHandler:^(NSModalResponse returnCode) {
            BOOL keepExisting = (returnCode == 1000);
            if (self.MergeAndClean.state == NSControlStateValueOn) {
                NSString *fileContent = [NSString stringWithContentsOfURL:openPanel.URL encoding:NSUTF8StringEncoding error:nil];
                NSMutableArray<NSDictionary<NSString *, NSString *> *> *parsedItems = [NSMutableArray array];
                if (fileContent != nil) {
                    NSArray<NSString *> *lines = [fileContent componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
                    for (NSUInteger idx = 1; idx < lines.count; idx++) {
                        NSString *line = lines[idx];
                        if (line.length == 0) continue;
                        NSRange pos = [line rangeOfString:@":"];
                        if (pos.location == NSNotFound) continue;
                        NSString *name = [line substringToIndex:pos.location];
                        NSString *content = [line substringFromIndex:pos.location + 1];
                        while (name.length == 0 && content.length > 0) {
                            NSRange nextPos = [content rangeOfString:@":"];
                            if (nextPos.location != NSNotFound) {
                                name = [name stringByAppendingFormat:@":%@", [content substringToIndex:nextPos.location]];
                                content = [content substringFromIndex:nextPos.location + 1];
                            } else {
                                break;
                            }
                        }
                        if (name.length > 0 && content.length > 0) {
                            [parsedItems addObject:@{@"replace": name, @"with": content}];
                        }
                    }
                }
                [self importMacroItems:parsedItems keepExisting:keepExisting];
            } else {
                readFromFile(openPanel.URL.path.UTF8String, keepExisting);
                [self saveAndReload];
            }
        }];
    }
}

- (IBAction)onExportToFile:(id)sender {
    NSSavePanel* savePanel = [NSSavePanel savePanel];
    savePanel.canCreateDirectories = YES;
    [savePanel setMessage:@"Chọn nơi lưu dữ liệu gõ tắt"];
    [savePanel setTitle:@"Chọn nơi lưu dữ liệu gõ tắt"];
    [savePanel setAllowedFileTypes:[NSArray arrayWithObjects:@"txt", nil]];
    [savePanel setExtensionHidden:NO];

    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *dirURL = savePanel.directoryURL ?: [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSString *baseName = @"OpenKeyMacro";
    NSString *defaultName = baseName;
    if (dirURL != nil && [fm fileExistsAtPath:[[dirURL URLByAppendingPathComponent:[NSString stringWithFormat:@"%@.txt", defaultName]] path]]) {
        NSInteger idx = 1;
        while (true) {
            NSString *candidate = [NSString stringWithFormat:@"%@_%02ld", baseName, (long)idx++];
            if (![fm fileExistsAtPath:[[dirURL URLByAppendingPathComponent:[NSString stringWithFormat:@"%@.txt", candidate]] path]]) {
                defaultName = candidate;
                break;
            }
        }
    }
    [savePanel setNameFieldStringValue:defaultName];
    if ([savePanel runModal] == NSModalResponseOK) {
        saveToFile(savePanel.URL.path.UTF8String);
    }
}

- (void)importMacroItems:(NSArray<NSDictionary<NSString *, NSString *> *> *)items keepExisting:(BOOL)keepExisting {
    BOOL mergeAndClean = (self.MergeAndClean.state == NSControlStateValueOn);
    NSMutableDictionary<NSString *, NSString *> *existingMap = [NSMutableDictionary dictionary];
    if (!keepExisting) {
        for (const string& t : self->macroText) {
            deleteMacro(t);
        }
    } else if (mergeAndClean) {
        for (size_t i = 0; i < self->macroText.size() && i < self->macroContent.size(); i++) {
            NSString *k = [NSString stringWithUTF8String:self->macroText[i].c_str()];
            NSString *v = [NSString stringWithUTF8String:self->macroContent[i].c_str()];
            if (k && v) existingMap[k] = v;
        }
    }
    for (NSDictionary<NSString *, NSString *> *dict in items) {
        NSString *replaceStr = dict[@"replace"];
        NSString *withStr = dict[@"with"];
        if (replaceStr.length == 0 || withStr.length == 0) continue;

        if (mergeAndClean) {
            NSString *candidateKey = replaceStr;
            NSInteger suffix = 2;
            BOOL skip = NO;
            while (existingMap[candidateKey] != nil) {
                if ([existingMap[candidateKey] isEqualToString:withStr]) {
                    skip = YES;
                    break;
                }
                candidateKey = [NSString stringWithFormat:@"%@%ld", replaceStr, (long)suffix++];
            }
            if (skip) continue;
            existingMap[candidateKey] = withStr;
            addMacro([candidateKey UTF8String], [withStr UTF8String]);
        } else {
            addMacro([replaceStr UTF8String], [withStr UTF8String]);
        }
    }
    [self saveAndReload];
}

- (IBAction)onLoadFromMac:(id)sender {
    NSDictionary *globalDomain = [[NSUserDefaults standardUserDefaults] persistentDomainForName:NSGlobalDomain];
    NSArray *rawItems = [globalDomain objectForKey:@"NSUserDictionaryReplacementItems"];
    if (![rawItems isKindOfClass:[NSArray class]] || rawItems.count == 0) {
        rawItems = [[NSUserDefaults standardUserDefaults] arrayForKey:@"NSUserDictionaryReplacementItems"];
    }
    if (![rawItems isKindOfClass:[NSArray class]] || rawItems.count == 0) {
        [self showMessage:@"Không tìm thấy dữ liệu gõ tắt trên macOS!"];
        return;
    }

    NSMutableArray<NSDictionary<NSString *, NSString *> *> *items = [NSMutableArray array];
    for (id obj in rawItems) {
        if (![obj isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *dict = (NSDictionary *)obj;
        id onVal = dict[@"on"];
        if (onVal != nil && ![onVal boolValue]) continue;
        id replaceObj = dict[@"replace"];
        id withObj = dict[@"with"];
        if (replaceObj == nil || withObj == nil) continue;
        NSString *replaceStr = [replaceObj isKindOfClass:[NSString class]] ? replaceObj : [replaceObj description];
        NSString *withStr = [withObj isKindOfClass:[NSString class]] ? withObj : [withObj description];
        if (replaceStr.length == 0 || withStr.length == 0) continue;
        [items addObject:@{@"replace": replaceStr, @"with": withStr}];
    }

    NSAlert* alert = [[NSAlert alloc] init];
    [alert setInformativeText:@"Bạn có muốn giữ lại các dữ liệu hiện tại không?"];
    [alert addButtonWithTitle:@"Có"];
    [alert addButtonWithTitle:@"Không"];
    [alert setMessageText:@"Dữ liệu gõ tắt"];
    [alert setAlertStyle:NSCriticalAlertStyle];
    [alert beginSheetModalForWindow:self.view.window completionHandler:^(NSModalResponse returnCode) {
        [self importMacroItems:items keepExisting:(returnCode == 1000)];
    }];
}

- (void)showMessage:(NSString*)msg {
    NSAlert* alert = [[NSAlert alloc] init];
    [alert setInformativeText:msg];
    [alert addButtonWithTitle:@"OK"];
    [alert setMessageText:@"Gõ tắt"];
    [alert setAlertStyle:NSCriticalAlertStyle];
    [alert beginSheetModalForWindow:self.view.window completionHandler:^(NSModalResponse returnCode) {
        
    }];
}

- (void)controlTextDidChange:(NSNotification *)notification {
    NSTextField *textField = [notification object];
    if (textField == self.macroName) {
        string text = [[self.macroName stringValue] UTF8String];
        if (hasMacro(text)) {
            [self.buttonAdd setTitle:MACRO_EDIT_TEXT];
        } else {
            [self.buttonAdd setTitle:MACRO_ADD_TEXT];
        }
    }
}

- (IBAction)onAutoCapButton:(NSButton *)sender {
    NSInteger val = sender.state == NSControlStateValueOn ? 1 : 0;
    vAutoCapsMacro = (int)val;
    [[NSUserDefaults standardUserDefaults] setInteger:vAutoCapsMacro forKey:@"vAutoCapsMacro"];
}

#pragma mark TableView
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return keys.size();
}

- (nullable NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(nullable NSTableColumn *)tableColumn row:(NSInteger)row {
    NSString* cellId;
    NSTableCellView* v = nil;
    if (tableColumn == tableView.tableColumns[0]) {
        cellId = @"MacroCell";
        v = [tableView makeViewWithIdentifier:cellId owner:self];
        [v.textField setStringValue:[NSString stringWithUTF8String:macroText[row].c_str()]];
    } else if (tableColumn == tableView.tableColumns[1]) {
        cellId = @"ContentCell";
        v = [tableView makeViewWithIdentifier:cellId owner:self];
        [v.textField setStringValue:[NSString stringWithUTF8String:macroContent[row].c_str()]];
    }
    if (v != nil) {
        v.toolTip = [NSString stringWithUTF8String:macroContent[row].c_str()];
    }
    return v;
}

- (BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)row {
    [self.macroName setStringValue:[NSString stringWithUTF8String:macroText[row].c_str()]];
    [self.macroContent setStringValue:[NSString stringWithUTF8String:macroContent[row].c_str()]];
    [self.buttonAdd setTitle:MACRO_EDIT_TEXT];
    return YES;
}

@end
