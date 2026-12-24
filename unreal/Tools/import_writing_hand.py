"""UE 5.9 Python. Use a private scratch project with GeometryScripting enabled.

First run exports two bind meshes for prepare_writing_hand.py. Second run
adds one grip to a new package via Geometry Script, preserving the original
source mesh, materials, speech shapes, skeleton and all non-hand vertices.
"""
import csv
from pathlib import Path
import unreal as ue

study=Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_saved_dir()))/'Study'
study.mkdir(exist_ok=True)
lib=ue.EditorAssetLibrary
sources={'VillageHale':'/Game/Firelight/Villagers/VillageHale/VillageHale',
         'river1':'/Game/Firelight/Stride/river1/river1'}
target='/Game/Firelight/Villagers/WritingHale/WritingHale'


def export():
    for name,key in sources.items():
        path=study/(name+'.fbx')
        if path.exists():
            continue
        task=ue.AssetExportTask()
        task.object=lib.load_asset(key)
        task.filename=str(path)
        task.automated=True
        task.prompt=False
        task.replace_identical=False
        opts=ue.FbxExportOption()
        opts.set_editor_property('level_of_detail',False)
        opts.set_editor_property('vertex_color',True)
        opts.set_editor_property('export_morph_targets',True)
        task.options=opts
        assert ue.Exporter.run_asset_export_task(task)


def shapes(mesh):
    return {item.get_name() for item in mesh.get_editor_property('morph_targets')}


def build(data):
    original=lib.load_asset(sources['VillageHale'])
    names=shapes(original)
    assert len(names)==6 and 'SayJaw' in names and 'PenGrip' not in names
    tool=ue.GeometryScript_AssetUtils
    edit=ue.DynamicMesh()
    options=ue.GeometryScriptCopyMeshFromAssetOptions()
    options.apply_build_settings=False
    lod=ue.GeometryScriptMeshReadLOD()
    lod.lod_type=ue.GeometryScriptLODType.SOURCE_MODEL
    _,status=tool.copy_mesh_from_skeletal_mesh(original,edit,options,lod)
    assert status==ue.GeometryScriptOutcomePins.SUCCESS,status
    _,points,gaps=edit.get_all_vertex_positions(False)
    vertices=points.convert_vector_list_to_array()
    # FBX splits at seams. Match in bind space and collapse identical splits.
    def key(x,y,z):
        return round(x*100),round(y*100),round(z*100)
    hand={}
    with data.open(encoding='ascii') as f:
        for row in csv.reader(f):
            x,y,z,dx,dy,dz=map(float,row)
            assert x<-33 and 66<z<100
            hand[key(x,y,z)]=(x,y,z,dx,dy,dz)
    count=0
    for i,v in enumerate(vertices):
        if v.x>-33 or not 66<v.z<100:
            continue
        k=key(v.x,v.y,v.z)
        row=hand.get(k)
        if not row:
            a,b,c=k
            row=next((hand[q] for q in ((a+x,b+y,c+z) for x in (-1,0,1)
                      for y in (-1,0,1) for z in (-1,0,1)) if q in hand),None)
        if not row:
            continue
        x,y,z,dx,dy,dz=row
        if (x-v.x)**2+(y-v.y)**2+(z-v.z)**2>.0005:
            continue
        _,ok=edit.set_vertex_position(i,ue.Vector(v.x+dx,v.y+dy,v.z+dz),True)
        assert ok
        count+=1
    ue.log(f'WRITING grip {count} of {len(vertices)} verts, {len(hand)} unique source points, gaps {gaps}')
    assert .95*len(hand)<=count<=2*len(hand)
    if lib.does_asset_exist(target):
        raise FileExistsError(target)
    # Work on a separate package so a failed edit never writes the source.
    item=ue.AssetToolsHelpers.get_asset_tools().duplicate_asset('WritingHale',target.rsplit('/',1)[0],original)
    assert item and item!=original
    opts=ue.GeometryScriptCopyMorphTargetToAssetOptions()
    opts.emit_transaction=False
    opts.overwrite_existing_target=False
    opts.copy_normals=False
    _,status=tool.copy_morph_target_to_skeletal_mesh(edit,item,'PenGrip',opts,ue.GeometryScriptMeshWriteLOD())
    assert status==ue.GeometryScriptOutcomePins.SUCCESS,status
    assert shapes(item)==names|{'PenGrip'} and shapes(original)==names
    assert item.get_editor_property('skeleton')==original.get_editor_property('skeleton')
    assert lib.save_loaded_asset(item,only_if_is_dirty=False)
    ue.log('WRITING ready')


data_file=study/'WritingHand.csv'
if data_file.is_file():
    build(data_file)
else:
    export()
