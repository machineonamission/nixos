# Mounted into LVA as /app/patches/sitecustomize.py. HA 2026.12 multiplies
# satellite audio by VoiceAssistantRequest.audio_settings.volume_multiplier;
# LVA omits that field, and protobuf's default 0.0 would make audio silent.
# Set it to 1.0 only for start requests that do not already provide settings.
import logging

try:
    from aioesphomeapi import api_pb2 as _pb

    _RealVoiceAssistantRequest = _pb.VoiceAssistantRequest

    def _voice_assistant_request(*args, **kwargs):
        msg = _RealVoiceAssistantRequest(*args, **kwargs)
        if msg.start and not msg.HasField("audio_settings"):
            msg.audio_settings.volume_multiplier = 1.0
        return msg

    _pb.VoiceAssistantRequest = _voice_assistant_request
    logging.getLogger("lva_sitecustomize").warning(
        "Patched VoiceAssistantRequest: audio_settings.volume_multiplier defaults to 1.0"
    )
except Exception:
    # A patch failure must not prevent LVA from starting; log it for diagnosis.
    logging.getLogger("lva_sitecustomize").exception(
        "VoiceAssistantRequest patch failed"
    )
