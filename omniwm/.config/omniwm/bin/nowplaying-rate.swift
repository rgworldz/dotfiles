import Foundation

// Prints two lines: playbackRate, then now-playing title (may be empty).
// Used by omniwm-media-fallback.sh to report real play/pause state for
// browser livestreams, whose MediaRemote info omits isPlaying.
let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
guard let h = dlopen(path, RTLD_NOW) else { print(-1); print(""); exit(0) }
typealias GetInfo = @convention(c) (dispatch_queue_t, @escaping (CFDictionary?) -> Void) -> Void
let fn = unsafeBitCast(dlsym(h, "MRMediaRemoteGetNowPlayingInfo"), to: GetInfo.self)
let sem = DispatchSemaphore(value: 0)
fn(DispatchQueue.global()) { info in
    if let info = info as NSDictionary? {
        let rate = info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber
        let title = info["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? ""
        print(rate?.doubleValue ?? -1)
        print(title)
    } else {
        print(-1)
        print("")
    }
    sem.signal()
}
_ = sem.wait(timeout: .now() + 4)
