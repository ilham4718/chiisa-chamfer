# encoding: UTF-8
# Chiisa Chamfer - chamfer RIM TERTUTUP (silinder, pipa, tepi atas balok).
# Rim = loop edge tertutup & datar. Hasilnya pita chamfer menyambung
# mengelilingi rim, dengan sudut sambung (miter) di setiap vertex.

require File.join(File.dirname(File.expand_path(__FILE__)), 'geom.rb')

module Chiisa
  module Chamfer
    module Rim
      TOL_PLANAR = 0.01   # relatif terhadap ukuran rim

      # ---------------------------------------------------------------
      # Deteksi
      # ---------------------------------------------------------------

      def self.detect(edges)
        closed = detect_closed(edges)
        return closed if closed

        completed = complete_rim(edges)
        return nil if completed.nil?

        result = detect_closed(completed)
        result[:completed] = true if result
        result
      end

      # Kalau yang dipilih hanya sebagian keliling, lengkapi ke seluruh loop
      # face yang sama (mis. seluruh tepi atas). Hanya kalau rantainya >= 3
      # edge dan semua edge memakai satu face yang sama.
      def self.complete_rim(edges)
        return nil if edges.nil? || edges.size < 3

        edges.each do |edge|
          return nil unless edge.valid?
          return nil unless edge.faces.size == 2
        end

        candidate = nil
        edges.first.faces.each do |face|
          next unless edges.all? { |edge| edge.faces.any? { |f| f.equal?(face) } }
          candidate = face
        end
        return nil if candidate.nil?

        loop_edges = candidate.outer_loop.edges
        return nil if loop_edges.size < 3 || loop_edges.size > 400
        return nil unless loop_edges.all? { |edge| edge.valid? && edge.faces.size == 2 }
        return nil unless edges.all? { |edge| loop_edges.any? { |other| other.equal?(edge) } }
        loop_edges
      end

      def self.detect_closed(edges)
        return nil if edges.nil? || edges.size < 3

        edges.each do |edge|
          return nil unless edge.valid?
          return nil unless edge.faces.size == 2
        end

        usage = Hash.new(0)
        edges.each { |edge| edge.vertices.each { |v| usage[v.entityID] += 1 } }
        return nil unless usage.values.all? { |count| count == 2 }

        chain = walk(edges)
        return nil if chain.nil? || chain.size < 3

        points = chain.map { |v| v.position.to_a }
        normal = newell(points)
        return nil if normal.nil?

        center = average(points)
        size = points.map { |p| Vec3.dist(p, center) }.max
        return nil if size < 1.0e-6
        tolerance = size * TOL_PLANAR

        points.each do |p|
          return nil if Vec3.dot(Vec3.sub(p, center), normal).abs > tolerance
        end

        basis = PlaneMath.basis(normal)
        return nil if basis.nil?
        flat = points.map { |p| PlaneMath.project(p, center, basis) }
        return nil unless convex?(flat)

        cap = nil
        edges.first.faces.each do |face|
          cap = face if Vec3.dot(face.normal.to_a, normal).abs > 0.99
        end
        return nil if cap.nil?

        axis = Vec3.unit(cap.normal.to_a)
        return nil if axis.nil?

        side = nil
        edges.each do |edge|
          edge.faces.each { |face| side = face unless face.equal?(cap) }
          break if side
        end
        return nil if side.nil?

        side_centroid = Sketch.centroid_of(side)
        return nil if side_centroid.nil?
        if Vec3.dot(axis, Vec3.sub(side_centroid, points[0])) > 0.0
          axis = Vec3.mul(axis, -1.0)
        end

        { center: center, normal: axis, points: points, chain: chain,
          edges: edges, basis: basis, flat: flat, cap: cap }
      end

      # ---------------------------------------------------------------
      # Pengerjaan
      # ---------------------------------------------------------------

      def self.apply(entities, instance, edges, info, d1, d2, params)
        flat = info[:flat]
        basis = info[:basis]
        center = info[:center]

        inner_flat = offset_vertices(flat, d1)
        return Sketch.fail('Nilai chamfer terlalu besar: garis offset melewati pusat rim.') if inner_flat.nil?

        axis = info[:normal]
        chain = info[:chain]
        count = chain.size
        outer = chain.map { |v| Vec3.sub(v.position.to_a, Vec3.mul(axis, d2)) }
        inner = inner_flat.map do |q|
          Vec3.add(center, Vec3.add(Vec3.mul(basis[0], q[0]), Vec3.mul(basis[1], q[1])))
        end

        expected = 0.0
        index = 0
        while index < count
          nxt = (index + 1) % count
          expected += piece_volume(info[:points][index], info[:points][nxt],
                                   inner[index], inner[nxt],
                                   outer[index], outer[nxt])
          index += 1
        end

        before_ids = {}
        entities.grep(Sketchup::Edge).each { |edge| before_ids[edge.entityID] = true }
        rim_edges = info[:edges]
        seed_ids = {}
        rim_edges.each { |edge| seed_ids[edge.entityID] = true }
        boxes = [Sketch.box_of(info[:points], (d1 + d2) * 1.5)]

        model = Sketchup.active_model
        volume_before = Sketch.volume_of(instance, rim_edges)
        started = model.start_operation('Chiisa Chamfer (rim)', true)
        if started == false
          return Sketch.fail('Ada operasi lain yang sedang berjalan. Selesaikan dulu, lalu ulangi.')
        end

        new_faces = []
        begin
          # Tutup dihapus dan diganti piringan dalam. Jangan bergantung pada
          # SketchUp membelah face saat edge loop ditambahkan.
          cap = info[:cap]
          if cap && cap.valid?
            begin
              cap.erase!
            rescue StandardError
              nil
            end
          end

          inner_face = nil
          begin
            inner_face = entities.add_face(inner.map { |p| point(p) })
          rescue StandardError
            inner_face = nil
          end
          raise 'Piringan dalam gagal dibuat (nilai chamfer terlalu besar?).' if inner_face.nil?
          inner_face.reverse! if Vec3.dot(inner_face.normal.to_a, axis) < 0.0

          add_loop(entities, outer)
          remove_band(entities, edges, center, axis, d2)

          index = 0
          while index < count
            nxt = (index + 1) % count
            face = add_face(entities, inner[index], inner[nxt], outer[nxt], outer[index])
            raise 'Permukaan chamfer gagal dibuat.' if face.nil?
            orient(face, axis, center, d1, d2)
            new_faces << face
            index += 1
          end

          Sketch.clean_dangling(entities, before_ids, seed_ids, boxes)

          boundary = new_faces.map { |face| face.valid? ? face.edges : [] }.flatten
          unless Sketch.region_solid?(boundary)
            raise 'Hasil chamfer rim tidak solid (' +
                  Sketch.edge_histogram(entities) + '). Dibatalkan.'
          end

          volume_after = Sketch.volume_of(instance, boundary)
          removed = volume_before - volume_after
          tolerance = [expected * 0.03, 2.0 / Sketch::MM3_PER_IN3].max
          if removed <= 0.0
            raise 'Volume tidak berkurang; pemotongan gagal.'
          end
          if (removed - expected).abs > tolerance
            raise format('Volume terpotong %.1f mm3, seharusnya %.1f mm3. Dibatalkan.',
                         removed * Sketch::MM3_PER_IN3, expected * Sketch::MM3_PER_IN3)
          end

          model.commit_operation
        rescue StandardError => error
          model.abort_operation
          return Sketch.fail(error.message.to_s)
        end

        result = { ok: true,
                   runs: count,
                   edges: rim_edges.size,
                   removed_mm3: removed * Sketch::MM3_PER_IN3,
                   expected_mm3: expected * Sketch::MM3_PER_IN3 }
        result[:note] = 'Rim dilengkapi otomatis dari seleksi (seluruh keliling diproses).' if info[:completed]
        result
      end

      # ---------------------------------------------------------------
      # Offset miter: tiap sisi digeser d1 ke dalam, vertex = potong
      # dua garis offset tetangga. Benar untuk poligon cembung apa pun.
      # ---------------------------------------------------------------

      def self.offset_vertices(flat, d1)
        count = flat.size
        normals = []
        count.times do |i|
          a = flat[i]
          b = flat[(i + 1) % count]
          dx = b[0] - a[0]
          dy = b[1] - a[1]
          length = Math.sqrt(dx * dx + dy * dy)
          return nil if length < 1.0e-12
          nx = -dy / length
          ny = dx / length
          mx = (a[0] + b[0]) * 0.5
          my = (a[1] + b[1]) * 0.5
          if (-mx) * nx + (-my) * ny < 0.0
            nx = -nx
            ny = -ny
          end
          normals << [nx, ny]
        end

        inner = []
        count.times do |i|
          prev = (i - 1 + count) % count
          point_a = [flat[i][0] + normals[prev][0] * d1,
                     flat[i][1] + normals[prev][1] * d1]
          dir_a = [flat[i][0] - flat[prev][0], flat[i][1] - flat[prev][1]]
          point_b = [flat[i][0] + normals[i][0] * d1,
                     flat[i][1] + normals[i][1] * d1]
          dir_b = [flat[(i + 1) % count][0] - flat[i][0],
                   flat[(i + 1) % count][1] - flat[i][1]]
          hit = line_intersection(point_a, dir_a, point_b, dir_b)
          return nil if hit.nil?
          # Titik hasil harus tetap di sisi yang sama dengan vertex aslinya.
          return nil if hit[0] * flat[i][0] + hit[1] * flat[i][1] <= 0.0
          inner << hit
        end
        inner
      end

      def self.line_intersection(p, d, q, e)
        denom = d[0] * e[1] - d[1] * e[0]
        return nil if denom.abs < 1.0e-12
        t = ((q[0] - p[0]) * e[1] - (q[1] - p[1]) * e[0]) / denom
        [p[0] + d[0] * t, p[1] + d[1] * t]
      end

      # ---------------------------------------------------------------
      # Bagian kecil geometri
      # ---------------------------------------------------------------

      # Buang pita atas dinding (antara rim dan loop luar). Kalau ada
      # permukaan yang masih turun melewati kedalaman chamfer, berarti
      # dinding belum terbelah: batalkan, jangan hapus.
      def self.remove_band(entities, rim_edges, center, axis, d2)
        rim_ids = {}
        rim_edges.each { |edge| rim_ids[edge.entityID] = true }
        band = entities.grep(Sketchup::Face).select do |face|
          face.edges.any? { |edge| rim_ids[edge.entityID] }
        end
        tolerance = d2 * 0.02 + 1.0e-6
        band.each do |face|
          face.vertices.each do |vertex|
            depth = Vec3.dot(Vec3.sub(vertex.position.to_a, center), axis)
            if depth < -d2 - tolerance
              raise 'Dinding tidak terbelah di kedalaman chamfer (loop luar gagal). Dibatalkan.'
            end
          end
        end
        entities.erase_entities(band) unless band.empty?
      end

      def self.add_loop(entities, points)
        result = []
        index = 0
        while index < points.size
          nxt = (index + 1) % points.size
          result << entities.add_line(point(points[index]), point(points[nxt]))
          index += 1
        end
        result
      end

      def self.add_face(entities, a, b, c, d)
        entities.add_face(point(a), point(b), point(c), point(d))
      rescue StandardError
        nil
      end

      def self.point(p)
        Geom::Point3d.new(p[0], p[1], p[2])
      end

      # Normal chamfer = kombinasi radial (d2) dan sumbu (d1).
      def self.orient(face, axis, center, d1, d2)
        centroid = Sketch.centroid_of(face)
        return if centroid.nil?
        radial = Vec3.sub(centroid, center)
        radial = Vec3.sub(radial, Vec3.mul(axis, Vec3.dot(radial, axis)))
        radial = Vec3.unit(radial)
        return if radial.nil?
        desired = Vec3.unit(Vec3.add(Vec3.mul(radial, d2), Vec3.mul(axis, d1)))
        return if desired.nil?
        face.reverse! if Vec3.dot(face.normal.to_a, desired) < 0.0
      end

      # Volume satu potongan sudut (6 titik) dengan aturan divergensi.
      def self.piece_volume(rim_a, rim_b, inner_a, inner_b, outer_a, outer_b)
        vertices = [rim_a, rim_b, inner_a, inner_b, outer_a, outer_b]
        pivot = average(vertices)
        triangles = [
          [rim_a, rim_b, inner_b], [rim_a, inner_b, inner_a],
          [rim_a, rim_b, outer_b], [rim_a, outer_b, outer_a],
          [inner_a, inner_b, outer_b], [inner_a, outer_b, outer_a],
          [rim_a, inner_a, outer_a], [rim_b, inner_b, outer_b]
        ]
        total = 0.0
        triangles.each do |tri|
          a = Vec3.sub(tri[0], pivot)
          b = Vec3.sub(tri[1], pivot)
          c = Vec3.sub(tri[2], pivot)
          total += Vec3.dot(a, Vec3.cross(b, c)).abs / 6.0
        end
        total
      end

      def self.convex?(flat)
        count = flat.size
        sign = 0
        count.times do |i|
          a = flat[i]
          b = flat[(i + 1) % count]
          c = flat[(i + 2) % count]
          cross = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
          next if cross.abs < 1.0e-12
          current = cross > 0.0 ? 1 : -1
          sign = current if sign.zero?
          return false if current != sign
        end
        true
      end

      def self.walk(edges)
        pool = {}
        edges.each { |edge| pool[edge.entityID] = edge }
        first = edges.first
        chain = [first.start]
        current = first.start
        used = {}
        loop do
          edge = nil
          pool.each_value do |candidate|
            next if used[candidate.entityID]
            if candidate.start.entityID == current.entityID
              edge = candidate
              current = candidate.end
              break
            elsif candidate.end.entityID == current.entityID
              edge = candidate
              current = candidate.start
              break
            end
          end
          return nil if edge.nil?
          used[edge.entityID] = true
          break if current.entityID == first.start.entityID
          chain << current
        end
        chain
      end

      def self.newell(points)
        nx = 0.0
        ny = 0.0
        nz = 0.0
        points.each_with_index do |p, index|
          q = points[(index + 1) % points.size]
          nx += (p[1] - q[1]) * (p[2] + q[2])
          ny += (p[2] - q[2]) * (p[0] + q[0])
          nz += (p[0] - q[0]) * (p[1] + q[1])
        end
        Vec3.unit([nx, ny, nz])
      end

      def self.average(points)
        sum = [0.0, 0.0, 0.0]
        points.each { |p| sum = Vec3.add(sum, p) }
        Vec3.mul(sum, 1.0 / points.size.to_f)
      end
    end
  end
end
