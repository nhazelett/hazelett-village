"""Detect 478 MediaPipe face landmarks. usage: landmarks.py image.png out.json"""
import sys, json, numpy as np, mediapipe as mp
from mediapipe.tasks import python as mpt
from mediapipe.tasks.python import vision
img_path, out = sys.argv[1], sys.argv[2]
opt = vision.FaceLandmarkerOptions(base_options=mpt.BaseOptions(model_asset_path=sys.argv[3] if len(sys.argv) > 3 else __import__('os').path.join(__import__('os').path.dirname(__file__), 'models', 'face_landmarker.task')),
    output_face_blendshapes=True, output_facial_transformation_matrixes=True, num_faces=1)
det = vision.FaceLandmarker.create_from_options(opt)
im = mp.Image.create_from_file(img_path)
r = det.detect(im)
if not r.face_landmarks:
    print('NO FACE'); sys.exit(2)
lm = np.array([[p.x, p.y, p.z] for p in r.face_landmarks[0]])
bs = {c.category_name: round(c.score, 3) for c in r.face_blendshapes[0]}
json.dump({'w': im.width, 'h': im.height, 'lm': lm.tolist(), 'matrix': np.array(r.facial_transformation_matrixes[0]).tolist(), 'blend': bs}, open(out, 'w'))
print('ok', len(lm), 'top blend', sorted(bs.items(), key=lambda x: -x[1])[:5])
