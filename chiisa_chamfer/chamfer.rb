# encoding: UTF-8
# Chiisa Chamfer - operasi geometri di SketchUp.
# Alur: rencanakan bidang potong -> iris -> buang serpihan sudut -> cek volume.

require File.join(File.dirname(File.expand_path(__FILE__)), 'geom.rb')
require File.join(File.dirname(File.expand_path(__FILE__)), 'rim.rb')

module Chiisa
  module Chamfer
    module Sketch
      IN_TO_MM = 25.4
      TOL      = 0.0005 / IN_TO_MM   # toleransi bidang, kira-kira 0.0005 mm
      TOL_PT   = 1.0e-6              # toleransi titik ujung (inci)
      MM3_PER_IN3 = IN_TO_MM * IN_TO_MM * IN_TO_MM

      # ---------------------------------------------------------------
      # Kumpulan data dari objek SketchUp
      # ---------------------------------------------------------------

      def self.face_info(face)
        return nil if face.nil?
        return nil unless face.valid?
        poly = face.outer_loop.vertices.map { |v| v.position.to_a }
        return nil if poly.size < 3
        { normal: face.normal.to_a, centroid: centroid(poly), polygon: poly }
      end

      def self.centroid(points)
        n = points.size.to_f
        sum = [0.0, 0.0, 0.0]
        points.each { |p| sum = Vec3.add(sum, p) }
        Vec3.mul(sum, 1.0 / n)
      end

      def self.centroid_of(face)
        verts = face.vertices
        return nil if verts.empty?
        centroid(verts.map { |v| v.position.to_a })
      end

      def self.share_vertex?(edge_a, edge_b)
        va = edge_a.vertices
        vb = edge_b.vertices
        va.any? { |v| vb.include?(v) }
      end

      # Cek solid tanpa bergantung versi SketchUp.
      # ComponentDefinition#manifold? baru ada di SketchUp 2026.2, jadi
      # tidak boleh dipakai di 2020/2025.
      def self.solid_definition?(defn)
        return false if defn.nil?
        return false unless defn.respond_to?(:entities)
        entities = defn.entities
        return false if entities.nil?

        faces = entities.grep(Sketchup::Face)
        return false if faces.empty?
        edges = entities.grep(Sketchup::Edge)
        return false if edges.empty?
        edges.each do |edge|
          return false unless edge.valid?
          return false unless edge.faces.size == 2
        end
        true
      end

      # Volume alternatif dari geometri (aturan divergensi). Dipakai kalau
      # instance.volume tidak tersedia.
      def self.mesh_volume(faces)
        total = 0.0
        faces.each do |face|
          loop_data = face.outer_loop
          next if loop_data.nil?
          points = loop_data.vertices.map { |v| v.position.to_a }
          next if points.size < 3
          a = points[0]
          i = 1
          while i < points.size - 1
            total += Vec3.dot(a, Vec3.cross(points[i], points[i + 1]))
            i += 1
          end
        end
        (total / 6.0).abs
      end

      def self.definition_volume(defn, instance)
        if instance && instance.respond_to?(:volume)
          value = instance.volume
          return value.to_f if value && value.to_f > 0.0
        end
        return 0.0 unless defn.respond_to?(:entities)
        mesh_volume(defn.entities.grep(Sketchup::Face))
      end

      # ---------------------------------------------------------------
      # Wilayah tersambung di sekitar edge yang dipilih.
      # Dipakai untuk geometri lepas (tanpa group) dan untuk memeriksa
      # soliditas tanpa tersandung benda lain di model yang sama.
      # ---------------------------------------------------------------

      def self.region_edges(seeds, limit = 40_000)
        found = {}
        queue = []
        seeds.each { |edge| queue << edge if edge && edge.valid? }
        until queue.empty?
          break if found.size > limit
          edge = queue.pop
          next if found[edge.entityID]
          found[edge.entityID] = edge
          edge.vertices.each do |vertex|
            vertex.edges.each do |neighbour|
              next if found[neighbour.entityID]
              queue << neighbour
            end
          end
        end
        found.values
      end

      def self.region_faces(seeds)
        faces = {}
        region_edges(seeds).each do |edge|
          edge.faces.each { |face| faces[face.entityID] = face }
        end
        faces.values
      end

      def self.region_solid?(seeds)
        list = region_edges(seeds)
        return false if list.empty?
        list.all? { |edge| edge.valid? && edge.faces.size == 2 }
      end

      def self.volume_of(instance, seeds)
        if instance && instance.respond_to?(:volume)
          value = instance.volume
          return value.to_f if value && value.to_f > 0.0
        end
        mesh_volume(region_faces(seeds))
      end

      # ---------------------------------------------------------------
      # Edge -> run (edge lurus yang tersambung digabung)
      # ---------------------------------------------------------------

      def self.build_runs(edges)
        edges = edges.uniq
        groups = {}

        edges.each do |edge|
          next unless edge.valid?
          faces = edge.faces
          if faces.size != 2
            return [nil, 'Edge harus punya tepat 2 permukaan. Garis lepas atau rusuk terbuka tidak bisa di-chamfer.']
          end
          key = [faces[0].entityID, faces[1].entityID].sort.join('-')
          groups[key] ||= { face1: faces[0], face2: faces[1], edges: [] }
          groups[key][:edges] << edge
        end

        runs = []
        groups.each_value do |group|
          result, error = chain_runs(group[:edges], group[:face1], group[:face2])
          return [nil, error] if error
          runs.concat(result)
        end
        [runs, nil]
      end

      def self.chain_runs(list, face1, face2)
        dirs = {}
        list.each do |edge|
          d = Vec3.unit(Vec3.sub(edge.end.position.to_a, edge.start.position.to_a))
          return [nil, 'Ada edge dengan panjang nol.' ] if d.nil?
          dirs[edge.entityID] = d
        end

        adjacency = {}
        list.each { |edge| adjacency[edge.entityID] = [] }

        i = 0
        while i < list.size
          j = i + 1
          while j < list.size
            ea = list[i]
            eb = list[j]
            if share_vertex?(ea, eb) &&
               Vec3.dot(dirs[ea.entityID], dirs[eb.entityID]).abs > 1.0 - 1.0e-9
              adjacency[ea.entityID] << eb.entityID
              adjacency[eb.entityID] << ea.entityID
            end
            j += 1
          end
          i += 1
        end

        by_id = {}
        list.each { |edge| by_id[edge.entityID] = edge }

        visited = {}
        runs = []
        list.each do |edge|
          next if visited[edge.entityID]

          stack = [edge.entityID]
          component = []
          until stack.empty?
            id = stack.pop
            next if visited[id]
            visited[id] = true
            component << by_id[id]
            adjacency[id].each { |nb| stack << nb unless visited[nb] }
          end

          if component.map { |e| adjacency[e.entityID].size }.any? { |d| d > 2 }
            return [nil, 'Ada pertemuan tiga edge lurus. Pilih edge-nya satu per satu.']
          end

          usage = {}
          component.each do |e|
            e.vertices.each { |v| usage[v.entityID] = (usage[v.entityID] || 0) + 1 }
          end

          ends = []
          component.each do |e|
            e.vertices.each do |v|
              next unless usage[v.entityID] == 1
              ends << v unless ends.any? { |other| other.entityID == v.entityID }
            end
          end

          if ends.size != 2
            return [nil, 'Edge membentuk lingkaran atau bercabang; belum didukung v0.1.']
          end

          runs << { a: ends[0].position.to_a,
                    b: ends[1].position.to_a,
                    edges: component,
                    face1: face1,
                    face2: face2 }
        end

        [runs, nil]
      end

      def self.adjacent_runs?(runs)
        i = 0
        while i < runs.size
          j = i + 1
          while j < runs.size
            ra = runs[i]
            rb = runs[j]
            [[ra[:a], rb[:a]], [ra[:a], rb[:b]],
             [ra[:b], rb[:a]], [ra[:b], rb[:b]]].each do |pair|
              return true if Vec3.dist(pair[0], pair[1]) < TOL_PT
            end
            j += 1
          end
          i += 1
        end
        false
      end

      # ---------------------------------------------------------------
      # Pemotongan satu run
      # ---------------------------------------------------------------

      def self.on_plane?(face, normal, point)
        return false unless face.valid?
        face_normal = face.normal.to_a
        return false if Vec3.len(face_normal) < 1.0e-9
        return false if Vec3.dot(face_normal, normal).abs < 0.999
        vertex = face.vertices.first
        return false if vertex.nil?
        Vec3.dot(Vec3.sub(vertex.position.to_a, point), normal).abs <= TOL
      end

      def self.margin_for(plan)
        along = plan[:len] * 0.10
        across = 3.0 * [plan[:d1], plan[:d2]].max + 1.0 / IN_TO_MM
        across > along ? across : along
      end

      def self.cut_run(entities, plan, params)
        normal = plan[:normal]
        p1 = plan[:p1]
        margin = margin_for(plan)

        points = cut_quad(plan, margin).map do |q|
          Geom::Point3d.new(q[0], q[1], q[2])
        end

        edges_before = entities.grep(Sketchup::Edge).size
        note = 'luar'

        # Percobaan 1: bidang potong ditaruh di konteks LAIN (grup sementara
        # di root model). Self-intersect di konteks yang sama tidak memotong
        # apa pun di SketchUp.
        cutter = nil
        temp = nil
        begin
          temp = Sketchup.active_model.entities.add_group
          cutter = temp.entities.add_face(points)
        rescue StandardError
          cutter = nil
        end

        if cutter
          begin
            entities.intersect_with(false, Geom::Transformation.new,
                                    entities, Geom::Transformation.new,
                                    false, [cutter])
          rescue StandardError => error
            note = 'irisan luar error: ' + error.message.to_s
          end
        else
          note = 'gagal membuat bidang potong di luar'
        end
        begin
          temp.erase! if temp && temp.valid?
        rescue StandardError
          nil
        end

        edges_after = entities.grep(Sketchup::Edge).size

        killed = erase_sliver(entities, plan, plan[:edges])
        if killed.zero?
          return format('Tidak ada serpihan sudut yang bisa dibuang (cara %s, edge %d -> %d).',
                        note, edges_before, edges_after)
        end

        boundary = plane_boundary_edges(entities, normal, p1)
        if boundary.empty?
          return 'Batas permukaan chamfer tidak ditemukan setelah pemotongan.'
        end

        chamfer = nil
        begin
          chamfer = entities.add_face(boundary)
        rescue StandardError
          chamfer = nil
        end
        if chamfer.nil?
          return format('Permukaan chamfer gagal ditutup (%d rusuk batas).', boundary.size)
        end

        finish_face(chamfer, plan, params)
        chamfer
      end

      def self.cut_quad(plan, margin)
        e = plan[:e]
        p1 = plan[:p1]
        p2 = plan[:p2]
        start = Vec3.sub(p1, Vec3.mul(e, margin))
        stop1 = Vec3.add(p1, Vec3.mul(e, plan[:len] + margin))
        stop2 = Vec3.add(p2, Vec3.mul(e, plan[:len] + margin))
        finish = Vec3.sub(p2, Vec3.mul(e, margin))
        [start, stop1, stop2, finish]
      end

      # Rusuk yang terletak di bidang potong dan tinggal punya satu permukaan
      # = mulut lubang yang harus ditutup jadi permukaan chamfer.
      def self.plane_boundary_edges(entities, normal, point)
        entities.grep(Sketchup::Edge).select do |edge|
          next false unless edge.valid?
          next false unless edge.faces.size == 1
          a = edge.start.position.to_a
          b = edge.end.position.to_a
          next false if Vec3.dot(Vec3.sub(a, point), normal).abs > TOL
          Vec3.dot(Vec3.sub(b, point), normal).abs <= TOL
        end
      end

      # Buang bagian solid yang ada di sisi "buang" bidang potong.
      # Hanya menyentuh permukaan yang tersambung ke edge asli, supaya
      # benda lain di dalam group yang sama tidak ikut kena.
      def self.erase_sliver(entities, plan, seed_edges)
        normal = plan[:normal]
        p1 = plan[:p1]

        removable = {}
        entities.grep(Sketchup::Face).each do |face|
          next unless face.valid?
          next if on_plane?(face, normal, p1)
          c = centroid_of(face)
          next if c.nil?
          removable[face.entityID] = face if Vec3.dot(Vec3.sub(c, p1), normal) > TOL
        end
        return 0 if removable.empty?

        seeds = []
        seed_edges.each do |edge|
          next unless edge.valid?
          edge.faces.each do |face|
            seeds << face if removable[face.entityID]
          end
        end
        return 0 if seeds.empty?

        killed = {}
        queue = seeds.dup
        until queue.empty?
          face = queue.shift
          next if killed[face.entityID]
          next unless face.valid?
          killed[face.entityID] = face
          face.edges.each do |edge|
            next unless edge.valid?
            edge.faces.each do |neighbour|
              next if killed[neighbour.entityID]
              queue << neighbour if removable[neighbour.entityID]
            end
          end
        end

        entities.erase_entities(killed.values)
        killed.size
      end

      def self.finish_face(face, plan, params)
        if Vec3.dot(face.normal.to_a, plan[:normal]) < 0.0
          face.reverse!
        end
        return true unless params[:soften]

        face.edges.each do |edge|
          next unless edge.valid?
          dir = Vec3.unit(Vec3.sub(edge.end.position.to_a, edge.start.position.to_a))
          next if dir.nil?
          next if Vec3.dot(dir, plan[:e]).abs < 0.999
          edge.soft = true
          edge.smooth = true
        end
        true
      end

      def self.clean_dangling(entities, before_ids, seed_ids, boxes)
        junk = entities.grep(Sketchup::Edge).select do |edge|
          next false unless edge.valid?
          next false unless edge.faces.empty?
          next true if seed_ids[edge.entityID]
          next true unless before_ids.key?(edge.entityID)
          in_any_box?(edge, boxes)
        end
        entities.erase_entities(junk) unless junk.empty?
      end

      # Garis lama yang terbelah oleh irisan bisa kehilangan kedua
      # permukaannya dan menggantung. Yang dibuang hanya garis tanpa
      # permukaan di sekitar bidang potong, bukan garis lain milik user.
      def self.in_any_box?(edge, boxes)
        return false if boxes.nil? || boxes.empty?
        a = edge.start.position.to_a
        b = edge.end.position.to_a
        boxes.any? do |box|
          [a, b].all? do |p|
            p[0] >= box[:min][0] && p[0] <= box[:max][0] &&
              p[1] >= box[:min][1] && p[1] <= box[:max][1] &&
              p[2] >= box[:min][2] && p[2] <= box[:max][2]
          end
        end
      end

      def self.box_of(points, pad)
        min = points[0].dup
        max = points[0].dup
        points.each do |p|
          3.times do |i|
            min[i] = p[i] if p[i] < min[i]
            max[i] = p[i] if p[i] > max[i]
          end
        end
        3.times do |i|
          min[i] -= pad
          max[i] += pad
        end
        { min: min, max: max }
      end

      def self.edge_histogram(entities)
        counts = [0, 0, 0]
        extra = 0
        entities.grep(Sketchup::Edge).each do |edge|
          n = edge.faces.size
          if n > 2
            extra += 1
          else
            counts[n] += 1
          end
        end
        format('edge tanpa face=%d, 1 face=%d, 2 face=%d, lebih=%d',
               counts[0], counts[1], counts[2], extra)
      end

      # ---------------------------------------------------------------
      # Jarak dari parameter dialog
      # ---------------------------------------------------------------

      def self.distances(params)
        mode = (params[:mode] || 'equal').to_s
        d1 = params[:d1].to_f
        d2 = params[:d2].to_f
        angle = params[:angle].to_f

        return [0.0, 0.0, 'Nilai chamfer harus lebih besar dari nol.'] if d1 <= 0.0

        if mode == 'two'
          return [0.0, 0.0, 'Nilai chamfer kedua harus lebih besar dari nol.'] if d2 <= 0.0
        elsif mode == 'angle'
          if angle <= 0.0 || angle >= 90.0
            return [0.0, 0.0, 'Sudut harus di antara 0 dan 90 derajat.']
          end
          d2 = d1 * Math.tan(angle * Math::PI / 180.0)
        else
          d2 = d1
        end

        d1, d2 = d2, d1 if params[:flip]
        [d1 / IN_TO_MM, d2 / IN_TO_MM, nil]
      end

      # ---------------------------------------------------------------
      # Entry point
      # ---------------------------------------------------------------

      def self.run(entities, instance, edges, params)
        return fail('Pilih minimal satu edge.') if edges.nil? || edges.empty?
        return fail('Konteks geometri tidak terbaca.') if entities.nil?

        unless region_solid?(edges)
          return fail('Bagian ini bukan solid tertutup (masih ada tepi terbuka). ' \
                      'Chamfer hanya untuk solid: tutup dulu lubang atau garis yang belum jadi bidang.')
        end

        d1, d2, error = distances(params)
        return fail(error) if error

        # Rim tertutup (silinder, pipa, tepi atas balok) ditangani terpisah:
        # hasilnya pita chamfer yang menyambung mengelilingi rim.
        rim = Rim.detect(edges)
        if rim
          return Rim.apply(entities, instance, edges, rim, d1, d2, params)
        end

        runs, error = build_runs(edges)
        return fail(error) if error
        return fail('Tidak ada edge yang bisa diproses.') if runs.empty?

        if adjacent_runs?(runs)
          return fail('Edge yang dipilih bersebelahan di satu sudut, bukan satu keliling penuh. ' \
                      'Chamfer v0.3 bisa: satu edge lurus, rantai lurus yang tersambung, ' \
                      'atau SELURUH keliling (rim) — termasuk tepi atas balok atau rim silinder.')
        end

        plans = []
        runs.each do |run_data|
          info1 = face_info(run_data[:face1])
          info2 = face_info(run_data[:face2])
          return fail('Permukaan di sekitar edge tidak terbaca.') if info1.nil? || info2.nil?

          plan = EdgePlan.build(run_data[:a], run_data[:b],
                                info1, info2, d1, d2, TOL_PT)
          return fail(plan[:error]) unless plan[:ok]
          plan[:edges] = run_data[:edges]
          plans << plan
        end

        expected = 0.0
        plans.each { |plan| expected += plan[:volume] }
        volume_before = volume_of(instance, edges)

        before_ids = {}
        entities.grep(Sketchup::Edge).each { |edge| before_ids[edge.entityID] = true }
        seed_ids = {}
        plans.each do |plan|
          plan[:edges].each { |edge| seed_ids[edge.entityID] = true }
        end
        boxes = plans.map { |plan| box_of(cut_quad(plan, margin_for(plan)), 1.0 / IN_TO_MM) }

        model = Sketchup.active_model
        started = model.start_operation('Chiisa Chamfer', true)
        if started == false
          return fail('Ada operasi lain yang sedang berjalan. Selesaikan dulu, lalu ulangi.')
        end

        chamfer_faces = []
        begin
          plans.each do |plan|
            result = cut_run(entities, plan, params)
            raise result if result.is_a?(String)
            chamfer_faces << result
          end
          clean_dangling(entities, before_ids, seed_ids, boxes)

          boundary_edges = chamfer_faces.map { |face| face.edges }.flatten
          unless region_solid?(boundary_edges)
            # Jaring pengaman: kalau masih ada mulut lubang yang belum
            # tertutup, coba tutup sekali lagi sebelum menyerah.
            plans.each do |plan|
              leftover = plane_boundary_edges(entities, plan[:normal], plan[:p1])
              next if leftover.empty?
              begin
                entities.add_face(leftover)
              rescue StandardError
                nil
              end
            end
            boundary_edges = chamfer_faces.map { |face| face.valid? ? face.edges : [] }.flatten
          end

          unless region_solid?(boundary_edges)
            raise 'Hasil potong membuat bagian ini tidak solid (' +
                  edge_histogram(entities) + '). Dibatalkan.'
          end

          volume_after = volume_of(instance, boundary_edges)
          removed = volume_before - volume_after
          tolerance = [expected * 0.20, 2.0 / MM3_PER_IN3].max
          if removed <= 0.0
            raise 'Volume tidak berkurang; pemotongan gagal.'
          end
          if (removed - expected).abs > tolerance
            raise format('Volume terpotong %.1f mm3, seharusnya sekitar %.1f mm3. ' \
                         'Dibatalkan supaya model tidak rusak (ujung edge mungkin miring).',
                         removed * MM3_PER_IN3, expected * MM3_PER_IN3)
          end

          model.commit_operation
        rescue StandardError => error
          model.abort_operation
          return fail(error.message.to_s)
        end

        { ok: true,
          runs: plans.size,
          edges: edges.size,
          removed_mm3: removed * MM3_PER_IN3,
          expected_mm3: expected * MM3_PER_IN3 }
      end

      def self.fail(text)
        if defined?(Log)
          Log.write('run gagal: ' + text.to_s)
        end
        { ok: false, error: text.to_s }
      end
    end
  end
end
