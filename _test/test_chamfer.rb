# encoding: UTF-8
# Uji headless Chiisa Chamfer: matematika, logika run, dialog, loader.
# Jalankan: ruby _test/test_chamfer.rb

$LOAD_PATH.unshift File.join(File.dirname(File.expand_path(__FILE__)), 'stub_lib')
require 'sketchup'

ROOT = File.expand_path('..', File.dirname(File.expand_path(__FILE__)))
require File.join(ROOT, 'chiisa_chamfer.rb')
require File.join(ROOT, 'chiisa_chamfer', 'geom.rb')
require File.join(ROOT, 'chiisa_chamfer', 'chamfer.rb')
require File.join(ROOT, 'chiisa_chamfer', 'dialog.rb')
require File.join(ROOT, 'chiisa_chamfer', 'main.rb')

V  = Chiisa::Chamfer::Vec3
PM = Chiisa::Chamfer::PlaneMath
EP = Chiisa::Chamfer::EdgePlan
SK = Chiisa::Chamfer::Sketch

$pass = 0
$fail = 0

def check(name, condition, detail = '')
  if condition
    $pass += 1
    puts format('LULUS %-46s %s', name, detail.to_s)
  else
    $fail += 1
    puts format('GAGAL %-46s %s', name, detail.to_s)
  end
end

def near(a, b, tol = 1.0e-6)
  (a - b).abs <= tol
end

MM3 = 25.4 * 25.4 * 25.4
S = 100.0 / 25.4

# ---------------------------------------------------------------------
# 1. Vektor dasar
# ---------------------------------------------------------------------
puts '--- vektor ---'
check('unit vektor nol = nil', V.unit([0.0, 0.0, 0.0]).nil?)
check('unit panjang 3-4-0 = 5', near(V.len([3.0, 4.0, 0.0]), 5.0))
check('cross X x Y = Z', V.cross([1, 0, 0], [0, 1, 0]) == [0, 0, 1],
      V.cross([1, 0, 0], [0, 1, 0]).inspect)
check('dot X . Y = 0', near(V.dot([1, 0, 0], [0, 1, 0]), 0.0))

# ---------------------------------------------------------------------
# 2. Titik di dalam poligon
# ---------------------------------------------------------------------
puts '--- poligon ---'
square = [[0.0, 0.0, 0.0], [10.0, 0.0, 0.0], [10.0, 10.0, 0.0], [0.0, 10.0, 0.0]]
normal = [0.0, 0.0, 1.0]
check('titik tengah persegi = dalam', PM.inside_polygon?([5.0, 5.0, 0.0], square, normal, 1.0e-6))
check('titik luar persegi = luar', !PM.inside_polygon?([15.0, 5.0, 0.0], square, normal, 1.0e-6))
check('titik di tepi = luar', !PM.inside_polygon?([10.0, 5.0, 0.0], square, normal, 1.0e-6))
check('titik di sudut = luar', !PM.inside_polygon?([0.0, 0.0, 0.0], square, normal, 1.0e-6))

elbow = [[0.0, 0.0, 0.0], [20.0, 0.0, 0.0], [20.0, 10.0, 0.0],
         [10.0, 10.0, 0.0], [10.0, 20.0, 0.0], [0.0, 20.0, 0.0]]
check('poligon cekung: titik di lengan = dalam',
      PM.inside_polygon?([5.0, 15.0, 0.0], elbow, normal, 1.0e-6))
check('poligon cekung: titik di lekuk = luar',
      !PM.inside_polygon?([15.0, 15.0, 0.0], elbow, normal, 1.0e-6))

# ---------------------------------------------------------------------
# 3. Bidang potong pada kubus
# ---------------------------------------------------------------------
puts '--- bidang potong ---'
top_face = { normal: [0.0, 0.0, 1.0],
             centroid: [S / 2, S / 2, 0.0],
             polygon: [[0.0, 0.0, 0.0], [S, 0.0, 0.0], [S, S, 0.0], [0.0, S, 0.0]] }
side_face = { normal: [1.0, 0.0, 0.0],
              centroid: [S, S / 2, -S / 2],
              polygon: [[S, 0.0, 0.0], [S, S, 0.0], [S, S, -S], [S, 0.0, -S]] }
a = [S, 0.0, 0.0]
b = [S, S, 0.0]
d10 = 10.0 / 25.4

plan = EP.build(a, b, top_face, side_face, d10, d10, 1.0e-6)
check('kubus, d=10: rencana jadi', plan[:ok], plan[:ok] ? '' : plan[:error].to_s)
if plan[:ok]
  check('titik offset 1 = 10 mm ke dalam atap',
        near(plan[:p1][0], S - d10, 1.0e-9) && near(plan[:p1][2], 0.0, 1.0e-9),
        plan[:p1].inspect)
  check('titik offset 2 = 10 mm ke bawah dinding',
        near(plan[:p2][2], -d10, 1.0e-9) && near(plan[:p2][0], S, 1.0e-9),
        plan[:p2].inspect)
  check('normal bidang potong menghadap luar',
        near(plan[:normal][0], Math.sqrt(0.5), 1.0e-9) &&
        near(plan[:normal][2], Math.sqrt(0.5), 1.0e-9),
        plan[:normal].inspect)
  check('sudut dihedral 90 derajat', near(plan[:theta], Math::PI / 2, 1.0e-9))
  check('volume potong = 5000 mm3 (L=100)', near(plan[:volume] * MM3, 5000.0, 0.5),
        format('%.3f mm3', plan[:volume] * MM3))
  check('lebar chamfer = 14.14 mm', near(plan[:width] * 25.4, Math.sqrt(200.0), 1.0e-6),
        format('%.3f mm', plan[:width] * 25.4))
end

plan_two = EP.build(a, b, top_face, side_face, 10.0 / 25.4, 20.0 / 25.4, 1.0e-6)
check('dua jarak 10/20: rencana jadi', plan_two[:ok], plan_two[:ok] ? '' : plan_two[:error].to_s)
if plan_two[:ok]
  check('dua jarak: volume = 10000 mm3', near(plan_two[:volume] * MM3, 10_000.0, 1.0),
        format('%.1f mm3', plan_two[:volume] * MM3))
  check('dua jarak: lebar = 22.36 mm',
        near(plan_two[:width] * 25.4, Math.sqrt(500.0), 1.0e-6),
        format('%.3f mm', plan_two[:width] * 25.4))
end

plan_big = EP.build(a, b, top_face, side_face, 200.0 / 25.4, 200.0 / 25.4, 1.0e-6)
check('nilai kebesaran ditolak', !plan_big[:ok] && plan_big[:error].include?('terlalu besar'),
      plan_big[:error].to_s)

plan_zero = EP.build(a, b, top_face, side_face, 0.0, 0.0, 1.0e-6)
check('nilai nol ditolak', !plan_zero[:ok], plan_zero[:error].to_s)

plan_short = EP.build(a, a, top_face, side_face, d10, d10, 1.0e-6)
check('edge nol ditolak', !plan_short[:ok] && plan_short[:error].include?('pendek'),
      plan_short[:error].to_s)

flat_a = { normal: [0.0, 0.0, 1.0],
           centroid: [S / 2, S / 2, 0.0],
           polygon: [[0.0, 0.0, 0.0], [S, 0.0, 0.0], [S, S, 0.0], [0.0, S, 0.0]] }
flat_b = { normal: [0.0, 0.0, 1.0],
           centroid: [S / 2, S / 2, 0.0],
           polygon: [[0.0, 0.0, 0.0], [S, 0.0, 0.0], [S, S, 0.0], [0.0, S, 0.0]] }
plan_flat = EP.build(a, b, flat_a, flat_b, d10, d10, 1.0e-6)
check('dua permukaan sejajar ditolak',
      !plan_flat[:ok] && plan_flat[:error].include?('sejajar'), plan_flat[:error].to_s)

# Kubus L: sudut cekung
l_horizontal = { normal: [0.0, 1.0, 0.0],
                 centroid: [150.0 / 25.4, 100.0 / 25.4, -50.0 / 25.4],
                 polygon: [[100.0 / 25.4, 100.0 / 25.4, 0.0],
                           [200.0 / 25.4, 100.0 / 25.4, 0.0],
                           [200.0 / 25.4, 100.0 / 25.4, -100.0 / 25.4],
                           [100.0 / 25.4, 100.0 / 25.4, -100.0 / 25.4]] }
l_vertical = { normal: [1.0, 0.0, 0.0],
               centroid: [100.0 / 25.4, 150.0 / 25.4, -50.0 / 25.4],
               polygon: [[100.0 / 25.4, 100.0 / 25.4, 0.0],
                         [100.0 / 25.4, 200.0 / 25.4, 0.0],
                         [100.0 / 25.4, 200.0 / 25.4, -100.0 / 25.4],
                         [100.0 / 25.4, 100.0 / 25.4, -100.0 / 25.4]] }
plan_concave = EP.build([100.0 / 25.4, 100.0 / 25.4, 0.0],
                        [100.0 / 25.4, 100.0 / 25.4, -100.0 / 25.4],
                        l_horizontal, l_vertical, 5.0 / 25.4, 5.0 / 25.4, 1.0e-6)
check('edge cekung ditolak', !plan_concave[:ok] && plan_concave[:error].include?('cekung'),
      plan_concave[:error].to_s)

# ---------------------------------------------------------------------
# 4. Parameter dialog -> jarak
# ---------------------------------------------------------------------
puts '--- parameter ---'
d1, d2, err = SK.distances(mode: 'equal', d1: 10.0, d2: 0.0, angle: 0.0)
check('mode sama: d1 = d2', err.nil? && near(d1, 10.0 / 25.4) && near(d2, d1))

d1, d2, err = SK.distances(mode: 'angle', d1: 10.0, d2: 0.0, angle: 45.0)
check('mode sudut 45: d2 = d1', err.nil? && near(d2, d1, 1.0e-12),
      format('%.6f in', d2))

d1, d2, err = SK.distances(mode: 'angle', d1: 10.0, d2: 0.0, angle: 30.0)
check('mode sudut 30: d2 = d1 tan 30', err.nil? && near(d2, d1 * Math.tan(Math::PI / 6), 1.0e-12),
      format('%.6f in', d2))

d1, d2, err = SK.distances(mode: 'two', d1: 10.0, d2: 20.0, angle: 0.0, flip: true)
check('flip menukar d1 <-> d2', err.nil? && near(d1, 20.0 / 25.4) && near(d2, 10.0 / 25.4))

_, _, err = SK.distances(mode: 'equal', d1: 0.0, d2: 0.0, angle: 0.0)
check('d1 nol ditolak', !err.nil?, err.to_s)

_, _, err = SK.distances(mode: 'angle', d1: 10.0, d2: 0.0, angle: 90.0)
check('sudut 90 derajat ditolak', !err.nil?, err.to_s)

_, _, err = SK.distances(mode: 'two', d1: 10.0, d2: 0.0, angle: 0.0)
check('mode dua jarak tanpa d2 ditolak', !err.nil?, err.to_s)

# ---------------------------------------------------------------------
# 5. Penggabungan edge lurus (runs)
# ---------------------------------------------------------------------
puts '--- run ---'
Vertex = Struct.new(:entityID, :position) do
  def to_a
    position
  end

  # Vertex SketchUp punya #edges; stub dibuat sama supaya region_edges
  # tidak tersandung method yang tidak ada.
  def edges
    []
  end
end

class FakeEdge < Sketchup::Edge
  attr_reader :entityID, :start, :end, :faces, :vertices, :parent

  def initialize(id, va, vb, face_a, face_b, parent = nil)
    @entityID = id
    @start = va
    @end = vb
    @faces = [face_a, face_b]
    @vertices = [va, vb]
    @parent = parent
  end

  def valid?
    true
  end
end

FacePair = Struct.new(:entityID)

face_a = FacePair.new(1)
face_b = FacePair.new(2)

v0 = Vertex.new(10, [0.0, 0.0, 0.0])
v1 = Vertex.new(11, [100.0, 0.0, 0.0])
v2 = Vertex.new(12, [200.0, 0.0, 0.0])
v3 = Vertex.new(13, [200.0, 100.0, 0.0])

e1 = FakeEdge.new(101, v0, v1, face_a, face_b)
e2 = FakeEdge.new(102, v1, v2, face_a, face_b)

runs, error = SK.build_runs([e1, e2])
check('dua edge lurus menyambung jadi 1 run', error.nil? && runs.size == 1,
      error.to_s)
if error.nil? && runs.size == 1
  check('panjang run gabungan 200 inci',
        near(V.dist(runs[0][:a], runs[0][:b]), 200.0, 1.0e-6),
        format('%.3f in', V.dist(runs[0][:a], runs[0][:b])))
end

e3 = FakeEdge.new(103, v2, v3, face_a, face_b)
runs, error = SK.build_runs([e1, e3])
check('edge tidak bersambung jadi run terpisah', error.nil? && runs.size == 2, error.to_s)
check('edge yang tidak bertemu bukan bersebelahan',
      error.nil? && !SK.adjacent_runs?(runs))

runs, error = SK.build_runs([e2, e3])
check('edge siku berbagai arah terpisah', error.nil? && runs.size == 2, error.to_s)
check('edge yang bertemu sudut ditandai bersebelahan',
      error.nil? && SK.adjacent_runs?(runs))

runs, error = SK.build_runs([e1])
check('satu edge jadi satu run', error.nil? && runs.size == 1, error.to_s)

# ---------------------------------------------------------------------
# 6. Konteks seleksi
# ---------------------------------------------------------------------
puts '--- konteks ---'
class FakeDefinition
  attr_reader :entityID, :instances, :entities

  def initialize(id, instances)
    @entityID = id
    @instances = instances
    @entities = Object.new
  end

  def manifold?
    true
  end
end

class FakeInstance
  attr_reader :parent

  def initialize(parent)
    @parent = parent
  end
end

# Harus terlihat seperti Edge asli: context_info memanggil region_solid?.
class FakeEdgeParent < Sketchup::Edge
  attr_reader :parent

  def initialize(parent)
    @parent = parent
  end

  def entityID
    9001
  end

  def valid?
    true
  end

  def vertices
    []
  end

  def faces
    [FacePair.new(1), FacePair.new(2)]
  end
end

model_like = Object.new
defn_one = FakeDefinition.new(1, [FakeInstance.new(model_like)])
defn_two = FakeDefinition.new(2, [FakeInstance.new(model_like)])

info = Chiisa::Chamfer.context_info([FakeEdgeParent.new(defn_one)])
check('satu group: info valid',
      info[:error].nil? && info[:entities].equal?(defn_one.entities), info[:error].to_s)
check('group tunggal: shared = 1', info[:shared] == 1, info[:shared].to_s)

info = Chiisa::Chamfer.context_info([FakeEdgeParent.new(defn_one), FakeEdgeParent.new(defn_two)])
check('dua group ditolak', info[:error].to_s.include?('berbeda'), info[:error].to_s)

info = Chiisa::Chamfer.context_info([FakeEdgeParent.new(model_like)])
check('edge dengan parent tak dikenal ditolak', info[:error].to_s.include?('group'), info[:error].to_s)

# Geometri lepas di ruang model harus didukung.
fake_model = Sketchup::Model.new
def fake_model.entities
  @fake_entities ||= Object.new
end
info = Chiisa::Chamfer.context_info([FakeEdgeParent.new(fake_model)])
check('edge lepas di ruang model diterima',
      info[:error].nil? && info[:instance].nil? && info[:entities].equal?(fake_model.entities),
      info[:error].to_s)

shared_defn = FakeDefinition.new(3, [FakeInstance.new(model_like), FakeInstance.new(model_like)])
info = Chiisa::Chamfer.context_info([FakeEdgeParent.new(shared_defn)])
check('definisi dipakai 2 instance terdeteksi', info[:shared] == 2, info[:shared].to_s)

# Entity#parent bisa berupa Group, bukan definisi.
class FakeGroupObject < Sketchup::Group
  def initialize(defn)
    @defn = defn
  end

  def definition
    @defn
  end
end

info = Chiisa::Chamfer.context_info([FakeEdgeParent.new(FakeGroupObject.new(defn_one))])
check('parent berupa Group tetap dikenali',
      info[:error].nil? && info[:entities].equal?(defn_one.entities),
      info[:error].to_s)

# ComponentDefinition di SketchUp 2020/2025 TIDAK punya manifold?.
class FakeComponentDef
  attr_reader :entityID, :instances, :entities

  def initialize(id, instances)
    @entityID = id
    @instances = instances
    @entities = Object.new
  end
end

component_def = FakeComponentDef.new(9, [FakeInstance.new(model_like)])
info = Chiisa::Chamfer.context_info([FakeEdgeParent.new(component_def)])
check('component tanpa manifold? tetap dikenali',
      info[:error].nil? && info[:entities].equal?(component_def.entities),
      info[:error].to_s)

# ---------------------------------------------------------------------
# 5b. Rim tertutup (silinder / tepi atas balok)
# ---------------------------------------------------------------------
puts '--- rim ---'
RIM = Chiisa::Chamfer::Rim

square_points = [[-10.0, -10.0, 0.0], [10.0, -10.0, 0.0],
                 [10.0, 10.0, 0.0], [-10.0, 10.0, 0.0]]
normal_z = RIM.newell(square_points)
check('newell persegi = sumbu Z', normal_z && (normal_z[2].abs - 1.0).abs < 1.0e-9,
      normal_z.inspect)

square_flat = [[-10.0, -10.0], [10.0, -10.0], [10.0, 10.0], [-10.0, 10.0]]
check('rim persegi dianggap cembung', RIM.convex?(square_flat))
check('rim cekung ditolak',
      !RIM.convex?([[0.0, 0.0], [10.0, 0.0], [10.0, 10.0], [5.0, 5.0], [0.0, 10.0]]))

inner_square = RIM.offset_vertices(square_flat, 2.0)
check('offset miter persegi = 8 dari pusat',
      inner_square && near(inner_square[0][0], -8.0) && near(inner_square[0][1], -8.0),
      inner_square.inspect)
check('offset melewati pusat ditolak', RIM.offset_vertices(square_flat, 11.0).nil?)

piece = RIM.piece_volume([1, 0, 0], [1, 1, 0], [0.9, 0, 0], [0.9, 1, 0],
                         [1, 0, -0.1], [1, 1, -0.1])
check('volume potongan = prisma segitiga', near(piece, 0.005, 1.0e-9), piece.to_s)

loop_vertices = [Vertex.new(20, [-10.0, -10.0, 0.0]), Vertex.new(21, [10.0, -10.0, 0.0]),
                 Vertex.new(22, [10.0, 10.0, 0.0]), Vertex.new(23, [-10.0, 10.0, 0.0])]
loop_edges = []
4.times do |i|
  loop_edges << FakeEdge.new(400 + i, loop_vertices[i], loop_vertices[(i + 1) % 4],
                             face_a, face_b)
end
chain = RIM.walk(loop_edges)
check('walk loop 4 edge jadi 4 vertex', chain && chain.size == 4,
      chain ? chain.size.to_s : 'nil')

# ---------------------------------------------------------------------
# 6b. Deteksi solid & volume cadangan
# ---------------------------------------------------------------------
puts '--- solid & volume ---'
FakePoint = Struct.new(:position)

class FakeFace < Sketchup::Face
  attr_reader :outer_loop

  def initialize(points)
    @outer_loop = Struct.new(:vertices).new(points.map { |p| FakePoint.new(p) })
  end
end

class FakeOpenEdge < Sketchup::Edge
  def initialize(faces)
    @faces = faces
  end

  def faces
    @faces
  end

  def valid?
    true
  end
end

cube_faces = [
  [[0.5, -0.5, -0.5], [0.5, 0.5, -0.5], [0.5, 0.5, 0.5], [0.5, -0.5, 0.5]],
  [[-0.5, -0.5, 0.5], [-0.5, 0.5, 0.5], [-0.5, 0.5, -0.5], [-0.5, -0.5, -0.5]],
  [[0.5, 0.5, -0.5], [-0.5, 0.5, -0.5], [-0.5, 0.5, 0.5], [0.5, 0.5, 0.5]],
  [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5]],
  [[-0.5, -0.5, 0.5], [0.5, -0.5, 0.5], [0.5, 0.5, 0.5], [-0.5, 0.5, 0.5]],
  [[-0.5, 0.5, -0.5], [0.5, 0.5, -0.5], [0.5, -0.5, -0.5], [-0.5, -0.5, -0.5]]
].map { |pts| FakeFace.new(pts) }

volume = SK.mesh_volume(cube_faces)
check('volume mesh kubus 1 in3 (cadangan)', near(volume, 1.0, 1.0e-9), volume.to_s)

face_a = FacePair.new(1)
face_b = FacePair.new(2)
closed = FakeEdge.new(201, v0, v1, face_a, face_b)
defn_closed = Struct.new(:entities).new([cube_faces[0], closed])
check('definisi solid terdeteksi', SK.solid_definition?(defn_closed))

open_defn = Struct.new(:entities).new([cube_faces[0], FakeOpenEdge.new([cube_faces[0]])])
check('tepi terbuka dianggap bukan solid', !SK.solid_definition?(open_defn))

empty_defn = Struct.new(:entities).new([])
check('definisi kosong bukan solid', !SK.solid_definition?(empty_defn))

instance_like = Object.new
def instance_like.volume
  2.5
end
check('volume diambil dari instance kalau ada',
      near(SK.definition_volume(defn_closed, instance_like), 2.5))
check('volume jatuh ke hitungan mesh kalau instance kosong',
      near(SK.definition_volume(Struct.new(:entities).new(cube_faces), nil), 1.0, 1.0e-9))

# on_plane? dulu memakai Vector3d#empty? yang TIDAK ADA di SketchUp.
class FakePlaneFace < Sketchup::Face
  def initialize(normal, points)
    @normal = normal
    @verts = points.map { |p| FakePoint.new(p) }
  end

  def normal
    @normal
  end

  def vertices
    @verts
  end

  def valid?
    true
  end
end

plane_face = FakePlaneFace.new(Geom::Vector3d.new(0.0, 0.0, 1.0),
                               [[0, 0, 0], [1, 0, 0], [1, 1, 0], [0, 1, 0]])
check('on_plane? benar untuk bidang yang sama',
      SK.on_plane?(plane_face, [0.0, 0.0, 1.0], [0.0, 0.0, 0.0]) == true)
check('on_plane? menolak bidang bergeser',
      SK.on_plane?(FakePlaneFace.new(Geom::Vector3d.new(0.0, 0.0, 1.0), [[0, 0, 0.5]]),
                   [0.0, 0.0, 1.0], [0.0, 0.0, 0.0]) == false)
check('on_plane? menolak normal berbeda',
      SK.on_plane?(FakePlaneFace.new(Geom::Vector3d.new(1.0, 0.0, 0.0), [[0, 0, 0]]),
                   [0.0, 0.0, 1.0], [0.0, 0.0, 0.0]) == false)

# Pembersihan garis menggantung hanya di sekitar bidang potong.
box = SK.box_of([[0, 0, 0], [10, 0, 0], [10, 10, 0], [0, 10, 0]], 1.0)
inside_edge = FakeEdge.new(301, Vertex.new(310, [2.0, 2.0, 0.0]),
                           Vertex.new(311, [8.0, 8.0, 0.0]), face_a, face_b)
outside_edge = FakeEdge.new(302, Vertex.new(312, [2.0, 2.0, 0.0]),
                            Vertex.new(313, [50.0, 8.0, 0.0]), face_a, face_b)
check('garis di dalam kotak potong terdeteksi', SK.in_any_box?(inside_edge, [box]))
check('garis di luar kotak potong tidak ikut', !SK.in_any_box?(outside_edge, [box]))

# ---------------------------------------------------------------------
# 7. Dialog
# ---------------------------------------------------------------------
puts '--- dialog ---'
defaults = { mode: 'two', d1: 7.5, d2: 12.5, angle: 30.0, soften: true }
html = Chiisa::Chamfer::Dialog.html({ defn: defn_one, edges: [1, 2, 3], shared: 1, solid: true },
                                    defaults)
check('html dialog terbentuk', html.is_a?(String) && html.size > 1000, html.size.to_s)
check('html memuat mode', html.include?('data-mode="two"'))
check('html memuat nilai awal d1', html.include?('d1:7.5'))
check('html memuat soften awal', html.include?('soften:true'))
check('html memanggil sketchup.apply', html.include?('sketchup.apply('))
check('html tidak memakai sketchup.callback', !html.include?('sketchup.callback('))
check('html tanpa peringatan instance', !html.include?('instance ikut berubah'))

html_warn = Chiisa::Chamfer::Dialog.html({ defn: defn_one, edges: [1], shared: 3, solid: true },
                                          defaults)
check('html memuat peringatan instance', html_warn.include?('3 instance'))

html_bad = Chiisa::Chamfer::Dialog.html({ defn: defn_one, edges: [1], shared: 1, solid: false },
                                         defaults)
check('html memuat peringatan bukan solid', html_bad.include?('bukan solid'))

# ---------------------------------------------------------------------
# 8. Loader & menu
# ---------------------------------------------------------------------
puts '--- loader ---'
check('versi plugin terbaca', Chiisa::Chamfer::VERSION_TEXT == '0.3.2',
      Chiisa::Chamfer::VERSION_TEXT)
check('teks cara pakai ada', Chiisa::Chamfer.about_text.include?('Chiisa Chamfer'))
check('selftest termuat', defined?(Chiisa::Chamfer::Selftest) ? true : false)
check('demo termuat', defined?(Chiisa::Chamfer::Demo) ? true : false)

token = 'uji-log-' + Time.now.to_i.to_s
Chiisa::Chamfer::Log.write(token)
check('log menulis & membaca', Chiisa::Chamfer::Log.tail(10).include?(token),
      Chiisa::Chamfer::Log.path)

# ---------------------------------------------------------------------
puts ''
puts format('Hasil: %d lulus, %d gagal.', $pass, $fail)
exit($fail.zero? ? 0 : 1)
