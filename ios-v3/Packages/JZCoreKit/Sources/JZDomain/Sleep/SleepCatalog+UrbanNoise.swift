// 城市 + 噪声（10 条）
extension SleepCatalog {
    /// urban（7 条）
    static let urbanSounds: [SleepSound] = [
        SleepSound(id: "highway", name: "高速公路", english: "Highway",
                   category: .urban, symbol: "road.lanes", path: "/sounds/urban/highway.mp3",
                   fileExtension: "mp3"),
        SleepSound(id: "road", name: "马路", english: "Road",
                   category: .urban, symbol: "road.lanes", path: "/sounds/urban/road.mp3",
                   fileExtension: "mp3"),
        SleepSound(id: "ambulance-siren", name: "救护车", english: "Ambulance Siren",
                   category: .urban, symbol: "cross.case.fill", path: "/sounds/urban/ambulance-siren.mp3",
                   fileExtension: "mp3"),
        SleepSound(id: "busy-street", name: "闹市", english: "Busy Street",
                   category: .urban, symbol: "building.2.fill", path: "/sounds/urban/busy-street.mp3",
                   fileExtension: "mp3"),
        SleepSound(id: "crowd", name: "人群", english: "Crowd",
                   category: .urban, symbol: "person.3.fill", path: "/sounds/urban/crowd.mp3",
                   fileExtension: "mp3"),
        SleepSound(id: "traffic", name: "车流", english: "Traffic",
                   category: .urban, symbol: "car.fill", path: "/sounds/urban/traffic.mp3",
                   fileExtension: "mp3"),
        SleepSound(id: "fireworks", name: "烟花", english: "Fireworks",
                   category: .urban, symbol: "sparkles", path: "/sounds/urban/fireworks.mp3",
                   fileExtension: "mp3"),
    ]
    /// noise（3 条）
    static let noiseSounds: [SleepSound] = [
        SleepSound(id: "white-noise", name: "白噪声", english: "White Noise",
                   category: .noise, symbol: "waveform", path: "/sounds/noise/white-noise.wav",
                   fileExtension: "wav"),
        SleepSound(id: "pink-noise", name: "粉噪声", english: "Pink Noise",
                   category: .noise, symbol: "waveform", path: "/sounds/noise/pink-noise.wav",
                   fileExtension: "wav"),
        SleepSound(id: "brown-noise", name: "棕噪声", english: "Brown Noise",
                   category: .noise, symbol: "waveform", path: "/sounds/noise/brown-noise.wav",
                   fileExtension: "wav"),
    ]
}
