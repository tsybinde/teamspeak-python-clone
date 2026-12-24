import asyncio
import math
import sys
import time
from array import array
from fractions import Fraction

import aiortc
from aiortc import MediaStreamTrack, RTCConfiguration, RTCPeerConnection
from aiortc.codecs import get_capabilities
from aiortc.mediastreams import MediaStreamError

SAMPLE_RATE = 48000
FRAME_MS = 20
SAMPLES_PER_FRAME = SAMPLE_RATE * FRAME_MS // 1000
FREQ_HZ = 440.0
MIN_PACKETS = 10
LOOPBACK_SECONDS = 1.5


class SineAudioTrack(MediaStreamTrack):
    kind = "audio"

    def __init__(self) -> None:
        super().__init__()
        self._pts = 0
        self._start: float | None = None

    async def recv(self):
        from av import AudioFrame

        if self._start is None:
            self._start = time.monotonic()

        frame = AudioFrame(format="s16", layout="mono", samples=SAMPLES_PER_FRAME)
        samples = array(
            "h",
            (
                int(32767 * 0.3 * math.sin(2 * math.pi * FREQ_HZ * i / SAMPLE_RATE))
                for i in range(SAMPLES_PER_FRAME)
            ),
        )
        frame.planes[0].update(samples.tobytes())
        frame.sample_rate = SAMPLE_RATE
        frame.pts = self._pts
        frame.time_base = Fraction(1, SAMPLE_RATE)
        self._pts += SAMPLES_PER_FRAME

        target = self._start + self._pts / SAMPLE_RATE
        delay = target - time.monotonic()
        if delay > 0:
            await asyncio.sleep(delay)

        return frame


def check_opus() -> bool:
    capabilities = get_capabilities("audio")
    mime_types = [codec.mimeType.lower() for codec in capabilities.codecs]
    found = "audio/opus" in mime_types
    print(f"opus: {'found' if found else 'missing'}")
    if not found:
        print(f"available audio codecs: {', '.join(mime_types)}")
    return found


async def run_loopback() -> int:
    config = RTCConfiguration(iceServers=[])
    sender = RTCPeerConnection(configuration=config)
    receiver = RTCPeerConnection(configuration=config)
    track = SineAudioTrack()
    sender.addTrack(track)

    remote_track_future: asyncio.Future = asyncio.get_running_loop().create_future()

    @receiver.on("track")
    def on_track(remote_track) -> None:
        if not remote_track_future.done():
            remote_track_future.set_result(remote_track)

    try:
        offer = await sender.createOffer()
        await sender.setLocalDescription(offer)
        await receiver.setRemoteDescription(sender.localDescription)

        answer = await receiver.createAnswer()
        await receiver.setLocalDescription(answer)
        await sender.setRemoteDescription(receiver.localDescription)

        remote_track = await asyncio.wait_for(remote_track_future, timeout=5)

        received = 0
        deadline = time.monotonic() + LOOPBACK_SECONDS
        while time.monotonic() < deadline:
            remaining = deadline - time.monotonic()
            try:
                await asyncio.wait_for(remote_track.recv(), timeout=max(remaining, 0.1))
            except (TimeoutError, MediaStreamError):
                break
            received += 1
        return received
    finally:
        track.stop()
        await sender.close()
        await receiver.close()


def main() -> int:
    print(f"aiortc: {aiortc.__version__}")
    if not check_opus():
        print("loopback: skipped (opus missing)")
        return 1

    try:
        received = asyncio.run(run_loopback())
    except Exception as exc:  # noqa: BLE001
        print(f"loopback: failed ({type(exc).__name__}: {exc})")
        return 1

    print(f"loopback: {received} packets received")
    if received < MIN_PACKETS:
        print(f"loopback: failed (need at least {MIN_PACKETS} packets)")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
