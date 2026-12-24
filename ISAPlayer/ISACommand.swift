//
//  IINACommand.swift
//  ISA Player
//
//  Created by lhc on 15/4/2017.
//  Copyright © 2017 lhc. All rights reserved.
//

import Foundation

enum ISACommand: String {

  case togglePIP = "toggle-pip"
  case openFile = "open-file"
  case openURL = "open-url"

  case audioPanel = "audio-panel"
  case videoPanel = "video-panel"
  case subPanel = "sub-panel"
  case playlistPanel = "playlist-panel"
  case chapterPanel = "chapter-panel"

  case toggleMusicMode = "toggle-music-mode"
  case liveText = "live-text"

  case flip = "toggle-flip"
  case mirror = "toggle-mirror"

  case biggerWindow = "bigger-window"
  case smallerWindow = "smaller-window"
  case fitToScreen = "fit-to-screen"

  case saveCurrentPlaylist = "save-playlist"
  case showCurrentFileInFinder = "show-current-file-in-finder"
  case deleteCurrentFile = "delete-current-file"
  case deleteCurrentFileHard = "delete-current-file-hard"

  case findOnlineSubs = "find-online-subs"
  case saveDownloadedSub = "save-downloaded-sub"

  // ISA Player
  case toggleBlackBars = "toggle-black-bars"
  // Favorite scenes (ISASceneAction)
  case sceneStart = "scene-start"
  case sceneEnd = "scene-end"
  case sceneQuick = "scene-quick"
  case sceneNext = "scene-next"
  case scenePrevious = "scene-previous"
  case sceneList = "scene-list"

}
