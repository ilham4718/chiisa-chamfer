# encoding: UTF-8
# Chiisa Chamfer - self test di dalam SketchUp.
# Membuat kubus uji sendiri, menjalankan chamfer, memeriksa volume & luas
# permukaan hasil, lalu menghapus kubus uji itu lagi.

module Chiisa
  module Chamfer
    module Selftest
      MM3 = 25.4 * 25.4 * 25.4

      def self.run
        model = Sketchup.active_model
        if model.nil?
          UI.messagebox('Belum ada model yang terbuka.')
          return
        end

        lines = []
        passed = 0
        failed = 0

        lines << 'Chiisa Chamfer Self Test v' + VERSION_TEXT
        lines << ''

        # Diagnosa cepat: apakah deteksi solid jalan di versi ini?
        probe = box(100.0)
        probe_faces = probe.entities.grep(Sketchup::Face).size
        probe_edges = probe.entities.grep(Sketchup::Edge).size
        probe_solid = Sketch.solid_definition?(probe.definition)
        lines << format('Diagnosa: kubus uji %d face, %d edge, solid=%s',
                        probe_faces, probe_edges, probe_solid ? 'ya' : 'TIDAK')
        probe.erase! if probe.valid?
        lines << ''

        # 1. mode sama, d = 10 mm, kubus 100 mm
        single = check_case('mode sama 10 mm', 5000.0) do |group, edge|
          Sketch.run(group.entities, group, [edge],
                     mode: 'equal', d1: 10.0, d2: 0.0, angle: 45.0,
                     flip: false, soften: false)
        end
        lines << single[:text]
        single[:ok] ? passed += 1 : failed += 1

        # 2. mode dua jarak, d1 = 10, d2 = 20 -> 10000 mm3
        two = check_case('dua jarak 10/20 mm', 10_000.0) do |group, edge|
          Sketch.run(group.entities, group, [edge],
                     mode: 'two', d1: 10.0, d2: 20.0, angle: 45.0,
                     flip: false, soften: false)
        end
        lines << two[:text]
        two[:ok] ? passed += 1 : failed += 1

        # 3. mode jarak + sudut 45 derajat -> sama dengan 10 mm
        angled = check_case('jarak+sudut 10 mm / 45', 5000.0) do |group, edge|
          Sketch.run(group.entities, group, [edge],
                     mode: 'angle', d1: 10.0, d2: 0.0, angle: 45.0,
                     flip: false, soften: false)
        end
        lines << angled[:text]
        angled[:ok] ? passed += 1 : failed += 1

        # 4. geometri lepas (tanpa group/component)
        loose = check_loose('geometri lepas 10 mm', 5000.0)
        lines << loose[:text]
        loose[:ok] ? passed += 1 : failed += 1

        # 5. rim silinder (pita chamfer konis)
        cylinder = check_cylinder('rim silinder 10 mm', 10.0)
        lines << cylinder[:text]
        cylinder[:ok] ? passed += 1 : failed += 1

        # 4. edge cekung harus ditolak
        concave = expect_reject('edge cekung ditolak', 'cekung') do
          group = l_prism
          edge = vertical_edge_at(group, 100.0, 100.0)
          result = Sketch.run(group.entities, group, [edge],
                              mode: 'equal', d1: 5.0, d2: 0.0, angle: 45.0,
                              flip: false, soften: false)
          group.erase! if group.valid?
          result
        end
        lines << concave[:text]
        concave[:ok] ? passed += 1 : failed += 1

        # 5. nilai terlalu besar harus ditolak
        too_big = expect_reject('nilai kebesaran ditolak', 'terlalu besar') do
          group = box(100.0)
          edge = top_edge_x(group, 100.0)
          result = Sketch.run(group.entities, group, [edge],
                              mode: 'equal', d1: 200.0, d2: 0.0, angle: 45.0,
                              flip: false, soften: false)
          group.erase! if group.valid?
          result
        end
        lines << too_big[:text]
        too_big[:ok] ? passed += 1 : failed += 1

        # 6. group bukan solid harus ditolak
        not_solid = expect_reject('group bukan solid ditolak', 'solid') do
          group = model.entities.add_group
          group.entities.add_face([0, 0, 0], [100, 0, 0], [100, 100, 0], [0, 100, 0])
          edge = group.entities.grep(Sketchup::Edge).first
          result = Sketch.run(group.entities, group, [edge],
                              mode: 'equal', d1: 5.0, d2: 0.0, angle: 45.0,
                              flip: false, soften: false)
          group.erase! if group.valid?
          result
        end
        lines << not_solid[:text]
        not_solid[:ok] ? passed += 1 : failed += 1

        lines << ''
        lines << format('Hasil: %d lulus, %d gagal.', passed, failed)
        lines << '' if failed.zero?
        lines << 'Catatan: kubus uji sudah dihapus lagi dari model.' if failed.zero?

        UI.messagebox(lines.join("\n"))
        lines.join("\n")
      end

      # ---------------------------------------------------------------
      # Pembantu
      # ---------------------------------------------------------------

      def self.check_case(label, expected_removed)
        model = Sketchup.active_model
        group = box(100.0)
        edge = top_edge_x(group, 100.0)
        volume_before = Sketch.definition_volume(group.definition, group) * MM3

        result = nil
        begin
          result = yield(group, edge)
          if result.nil? || !result[:ok]
            text = format('GAGAL %-24s %s', label, result ? result[:error] : 'tanpa hasil')
            return { ok: false, text: text }
          end

          volume_after = Sketch.definition_volume(group.definition, group) * MM3
          removed = volume_before - volume_after
          manifold = Sketch.solid_definition?(group.definition)

          volume_ok = (removed - expected_removed).abs <= expected_removed * 0.02
          ok = volume_ok && manifold
          text = format('%s %-24s potong %.0f/%.0f mm3, solid %s',
                        ok ? 'LULUS' : 'GAGAL', label, removed, expected_removed,
                        manifold ? 'ya' : 'TIDAK')
          { ok: ok, text: text }
        rescue StandardError => error
          { ok: false, text: format('GAGAL %-24s error: %s', label, error.message) }
        ensure
          group.erase! if group && group.valid?
        end
      end

      # Uji jalur geometri lepas: kubus dibuat langsung di ruang model.
      def self.check_loose(label, expected_removed)
        model = Sketchup.active_model
        ents = model.entities
        before_ids = {}
        ents.each { |entity| before_ids[entity.entityID] = true }

        s = 100.0 / 25.4
        face = ents.add_face([0, 0, 0], [s, 0, 0], [s, s, 0], [0, s, 0])
        face.pushpull(-s)
        edge = loose_top_edge_x(ents, 100.0)
        volume_before = Sketch.volume_of(nil, [edge]) * MM3

        result = Sketch.run(ents, nil, [edge],
                            mode: 'equal', d1: 10.0, d2: 0.0, angle: 45.0,
                            flip: false, soften: false)
        if result.nil? || !result[:ok]
          return { ok: false, text: format('GAGAL %-24s %s', label,
                                           result ? result[:error] : 'tanpa hasil') }
        end

        own_faces = ents.grep(Sketchup::Face).reject { |f| before_ids.key?(f.entityID) }
        volume_after = Sketch.mesh_volume(own_faces) * MM3
        removed = volume_before - volume_after
        ok = (removed - expected_removed).abs <= expected_removed * 0.02
        text = format('%s %-24s potong %.0f/%.0f mm3, tanpa group',
                      ok ? 'LULUS' : 'GAGAL', label, removed, expected_removed)
        { ok: ok, text: text }
      rescue StandardError => error
        { ok: false, text: format('GAGAL %-24s error: %s', label, error.message) }
      ensure
        begin
          unless before_ids.nil? || ents.nil?
            junk = ents.to_a.select { |entity| !before_ids.key?(entity.entityID) }
            ents.erase_entities(junk) unless junk.empty?
          end
        rescue StandardError
          nil
        end
      end

      def self.loose_top_edge_x(ents, x_mm)
        target = x_mm / 25.4
        ents.grep(Sketchup::Edge).each do |edge|
          a = edge.start.position.to_a
          b = edge.end.position.to_a
          next unless a[2].abs < 0.001 && b[2].abs < 0.001
          next unless (a[0] - target).abs < 0.002 && (b[0] - target).abs < 0.002
          return edge
        end
        raise 'edge uji lepas tidak ketemu'
      end

      # Uji rim silinder: pita chamfer harus mengelilingi rim.
      def self.check_cylinder(label, d_mm)
        group = cylinder_group(50.0, 100.0, 24)
        rim = top_rim_edges(group, 50.0)
        if rim.empty?
          return { ok: false, text: format('GAGAL %-24s rim tidak ketemu', label) }
        end

        volume_before = Sketch.definition_volume(group.definition, group) * MM3
        result = Sketch.run(group.entities, group, rim,
                            mode: 'equal', d1: d_mm, d2: 0.0, angle: 45.0,
                            flip: false, soften: false)
        if result.nil? || !result[:ok]
          return { ok: false, text: format('GAGAL %-24s %s', label,
                                           result ? result[:error] : 'tanpa hasil') }
        end

        volume_after = Sketch.definition_volume(group.definition, group) * MM3
        removed = volume_before - volume_after
        expected = result[:expected_mm3]
        solid = Sketch.solid_definition?(group.definition)
        ok = (removed - expected).abs <= expected * 0.03 && solid
        text = format('%s %-24s potong %.0f/%.0f mm3, solid %s',
                      ok ? 'LULUS' : 'GAGAL', label, removed, expected,
                      solid ? 'ya' : 'TIDAK')
        { ok: ok, text: text }
      rescue StandardError => error
        { ok: false, text: format('GAGAL %-24s error: %s', label, error.message) }
      ensure
        group.erase! if group && group.valid?
      end

      def self.cylinder_group(radius_mm, height_mm, segments)
        radius = radius_mm / 25.4
        height = height_mm / 25.4
        group = Sketchup.active_model.entities.add_group
        circle = group.entities.add_circle([0, 0, 0], [0, 0, 1], radius, segments)
        face = group.entities.add_face(circle)
        face.pushpull(-height)
        group
      end

      def self.top_rim_edges(group, radius_mm)
        radius = radius_mm / 25.4
        group.entities.grep(Sketchup::Edge).select do |edge|
          a = edge.start.position.to_a
          b = edge.end.position.to_a
          next false unless a[2].abs < 0.001 && b[2].abs < 0.001
          ra = Math.sqrt(a[0] * a[0] + a[1] * a[1])
          rb = Math.sqrt(b[0] * b[0] + b[1] * b[1])
          (ra - radius).abs < 0.01 && (rb - radius).abs < 0.01
        end
      end

      def self.expect_reject(label, keyword)
        result = yield
        ok = result && result[:ok] == false && result[:error].to_s.include?(keyword)
        text = format('%s %-24s %s', ok ? 'LULUS' : 'GAGAL', label,
                      ok ? 'ditolak dengan pesan benar' : (result ? result[:error].to_s : 'tanpa hasil'))
        { ok: ok, text: text }
      end

      def self.box(size_mm)
        s = size_mm / 25.4
        group = Sketchup.active_model.entities.add_group
        face = group.entities.add_face([0, 0, 0], [s, 0, 0], [s, s, 0], [0, s, 0])
        face.pushpull(-s)
        group
      end

      def self.l_prism
        pts = [[0, 0], [200, 0], [200, 100], [100, 100], [100, 200], [0, 200]]
        group = Sketchup.active_model.entities.add_group
        points = pts.map { |p| [p[0] / 25.4, p[1] / 25.4, 0.0] }
        face = group.entities.add_face(points)
        face.pushpull(-(100.0 / 25.4))
        group
      end

      # Rusuk atas kubus yang sejajar sumbu Y dan berada di x tertentu (mm).
      def self.top_edge_x(group, x_mm)
        target = x_mm / 25.4
        group.entities.grep(Sketchup::Edge).each do |edge|
          a = edge.start.position.to_a
          b = edge.end.position.to_a
          next unless a[2].abs < 0.001 && b[2].abs < 0.001
          next unless (a[0] - target).abs < 0.002 && (b[0] - target).abs < 0.002
          return edge
        end
        raise 'edge uji tidak ketemu (rusuk atas x=' + x_mm.to_s + ' mm)'
      end

      # Rusuk vertikal pada x,y tertentu (mm), dipakai untuk sudut cekung.
      def self.vertical_edge_at(group, x_mm, y_mm)
        tx = x_mm / 25.4
        ty = y_mm / 25.4
        group.entities.grep(Sketchup::Edge).each do |edge|
          a = edge.start.position.to_a
          b = edge.end.position.to_a
          next unless (a[0] - tx).abs < 0.002 && (b[0] - tx).abs < 0.002
          next unless (a[1] - ty).abs < 0.002 && (b[1] - ty).abs < 0.002
          next unless (a[2] - b[2]).abs > 0.001
          return edge
        end
        raise 'edge vertikal uji tidak ketemu di ' + x_mm.to_s + ',' + y_mm.to_s + ' mm'
      end

    end

    # Bukti visual: bikinkan contoh nyata di model, jangan dihapus.
    module Demo
      def self.run
        model = Sketchup.active_model
        if model.nil?
          UI.messagebox('Belum ada model yang terbuka.')
          return nil
        end

        group = Selftest.box(100.0)
        edge = Selftest.top_edge_x(group, 100.0)
        result = Sketch.run(group.entities, group, [edge],
                            mode: 'equal', d1: 10.0, d2: 0.0, angle: 45.0,
                            flip: false, soften: false)

        if result[:ok]
          begin
            model.active_view.zoom_extents
          rescue StandardError
            nil
          end
          UI.messagebox(format("Contoh chamfer dibuat di model ini.\n\n" \
                               "Kubus 100 mm, chamfer 10 mm pada satu rusuk atas.\n" \
                               "Volume terpotong %.1f mm3 (hitungan %.1f mm3).\n\n" \
                               'Putar modelnya: rusuk itu harus miring 45 derajat, ' \
                               'dengan satu permukaan baru yang rata dan menyambung rapi.',
                               result[:removed_mm3], result[:expected_mm3]))
        else
          UI.messagebox('Contoh gagal: ' + result[:error].to_s)
        end
        result
      end
    end
  end
end
