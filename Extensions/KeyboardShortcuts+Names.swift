//
//  KeyboardShortcuts+Names.swift
//  Screen censor
//
//  Created by Егор Грива on 10.03.2025.
//

import KeyboardShortcuts



extension KeyboardShortcuts.Name {
    //отобразить все панели
    static let toggleAllPanelsOpen = Self("toggleAllPanelsOpen")
    //спрятать все панели
    static let toggleAllPanelsClose = Self("toggleAllPanelsClose")
    //отключить кнопки
    static let toggleAllButtons = Self("toggleAllButtons")
    //заблокировать/разблокировать перемещение панелей
    static let togglePanelsMovementLock = Self("togglePanelsMovementLock")
    //сохранить быстро
    static let saveAllPanelsFast = Self("saveAllPanelsFast")
    //сохранить с именем
    static let saveAllPanelsWithName = Self("saveAllPanelsWithName")
    
    //Перемещение на экран
    static let screen1 = Self("screen1")
    static let screen2 = Self("screen2")
    static let screen3 = Self("screen3")
    
    //вызов первого пресета
    static let preset1 = Self("preset1")
    static let preset2 = Self("preset2")
    static let preset3 = Self("preset3")
    
    //закрыть все кнопки
    static let closeAllPanels = Self("closeAllPanels")
    
    //добавить статичные панели
    //черная
    static let black = Self("black")
    //стеклянная
    static let glass = Self("glass")
    //Затемненная
    static let blur = Self("blur")
    //цветная
    static let color = Self("color")
    
    //Добавить динамические панели
    //текс
    static let text = Self("text")
    //картинка
    static let image = Self("image")
    //видео
    static let video = Self("video")
    //веб
    static let web = Self("web")
    //гиф
    static let gif = Self("gif")
}
