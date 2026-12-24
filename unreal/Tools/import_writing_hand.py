"""UE 5.9 Python. Use a private scratch project with GeometryScripting enabled.

Export installed bind meshes for prepare_writing_hand.py or prepare_sleeves.py.
Rerun to add each prepared shape in its own new package via Geometry Script.
The original mesh, materials, skeleton and speech shapes stay intact.
"""
import csv
from pathlib import Path
import unreal as ue

study=Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_saved_dir()))/'Study'
study.mkdir(exist_ok=True)
lib=ue.EditorAssetLibrary
sources={'VillageHale':'/Game/Firelight/Villagers/VillageHale/VillageHale',
         'VillageBramble':'/Game/Firelight/Villagers/VillageBramble/VillageBramble',
         'river1':'/Game/Firelight/Stride/river1/river1'}


def export():
    for name,key in sources.items():
        path=study/(name+'.fbx')
        if path.exists() or not lib.does_asset_exist(key):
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


def build(file_name,source,package,shape):
    data=study/file_name
    target=f'/Game/Firelight/Villagers/{package}/{package}'
    if not data.is_file() or lib.does_asset_exist(target):
        return
    original=lib.load_asset(sources[source])
    names=shapes(original)
    assert len(names)==6 and 'SayJaw' in names and shape not in names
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
    def in_region(x,y,z):
        if source=='VillageBramble':
            return 27<abs(x)<31 and -9<y<5 and 121<z<138
        return x<-33 and 66<z<100
    deltas={}
    with data.open(encoding='ascii') as f:
        for row in csv.reader(f):
            x,y,z,dx,dy,dz=map(float,row)
            assert in_region(x,y,z)
            deltas[key(x,y,z)]=(x,y,z,dx,dy,dz)
    count=0
    for i,v in enumerate(vertices):
        if not in_region(v.x,v.y,v.z):
            continue
        k=key(v.x,v.y,v.z)
        row=deltas.get(k)
        if not row:
            a,b,c=k
            row=next((deltas[q] for q in ((a+x,b+y,c+z) for x in (-1,0,1)
                      for y in (-1,0,1) for z in (-1,0,1)) if q in deltas),None)
        if not row:
            continue
        x,y,z,dx,dy,dz=row
        if (x-v.x)**2+(y-v.y)**2+(z-v.z)**2>.0005:
            continue
        _,ok=edit.set_vertex_position(i,ue.Vector(v.x+dx,v.y+dy,v.z+dz),True)
        assert ok
        count+=1
    ue.log(f'WRITING {shape} {count} of {len(vertices)} verts, {len(deltas)} unique source points, gaps {gaps}')
    assert .95*len(deltas)<=count<=2*len(deltas)
    if shape=='SleeveFit':
        assert count==432
    # Work on a separate package so a failed edit never writes the source.
    item=ue.AssetToolsHelpers.get_asset_tools().duplicate_asset(package,target.rsplit('/',1)[0],original)
    assert item and item!=original
    opts=ue.GeometryScriptCopyMorphTargetToAssetOptions()
    opts.emit_transaction=False
    opts.overwrite_existing_target=False
    opts.copy_normals=False
    _,status=tool.copy_morph_target_to_skeletal_mesh(edit,item,shape,opts,ue.GeometryScriptMeshWriteLOD())
    assert status==ue.GeometryScriptOutcomePins.SUCCESS,status
    assert shapes(item)==names|{shape} and shapes(original)==names
    assert item.get_editor_property('skeleton')==original.get_editor_property('skeleton')
    assert lib.save_loaded_asset(item,only_if_is_dirty=False)
    ue.log('WRITING ready')


export()
build('WritingHand.csv','VillageHale','WritingHale','PenGrip')
build('Sleeves.csv','VillageBramble','TailoredBramble','SleeveFit')
