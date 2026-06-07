import os

script_path = '/Users/okano/Desktop/DEV/SplatStereo/website/script.js'

with open(script_path, 'r', encoding='utf-8') as f:
    script_content = f.read()

en_insert = """            'upd-110b-2': 'Improved keyframe editing UI (integration of video styles).',
            'upd-110b-3': 'Added a shortcut to stop preview (Command + .).',
            'upd-110b-4': 'Resolved rendering deadlocks and tightened memory deallocation.',
            'upd-108b-1': 'Fixed stereoscopic border thickness to absolute pixel values, independent of aspect ratio.',
            'upd-107b-1': 'Added outer stereoscopic borders (Outer Stereo Borders).',
            'upd-107b-2': 'Supported saving and restoring project display settings (Aspect Ratio, Stereoscopic Mode).',
            'upd-107b-3': 'Changed the default stereoscopic mode to "Grayscale Anaglyph".',
            'upd-107b-4': 'Improved precision of "Wait Time" and "Frame Drop" settings during playback.',
            'upd-107b-5': 'Prevented duplicate keyframe creation and black screen occurrences during initial keyframe generation.',
            'upd-107b-6': 'Improved depth map rendering stability (Metal validation fixes).',
            'upd-106b-1': 'Improved stability when generating keyframe thumbnails (fixed black screen capture).',
            'upd-106b-2': 'Revamped inspector navigation into a mutually exclusive design.',
            'upd-106b-3': 'Synchronized toolbar icon colors with each section\\'s accent color.',
            'upd-106b-4': 'Robustified sidebar scrolling behavior and expansion logic.',
            'upd-105b-1': 'Optimized loading of large models (prevented freezing through asynchronous loading).',
            'upd-105b-2': 'Improved stability during scene loading (fixed a race condition where the screen went black immediately after loading).',
            'upd-105b-3': 'Enhanced robustness of the model injection process into the viewer.',
            'upd-105b-4': 'Refreshed application icon (improved visibility).',
            'upd-104b-1': 'Stabilized Undo/Redo functionality and expanded support to all parameters.',
            'upd-104b-2': 'Optimized GPU memory (prevented HydraRenderingService bloat).',
            'upd-104b-3': 'Improved cleanup processes upon app termination and project switching.',
"""

# Replace in the english block only
target_str = "'upd-110b-1': 'Improved GPU rendering stability (prevented system freezes).',\n"

# The string might appear only once, in the English block, because in Japanese it's 'GPU レンダリングの...'
# Let's verify
if target_str in script_content:
    script_content = script_content.replace(target_str, target_str + en_insert)
    with open(script_path, 'w', encoding='utf-8') as f:
        f.write(script_content)
    print("Successfully patched missing beta translations.")
else:
    print("Target string not found.")
