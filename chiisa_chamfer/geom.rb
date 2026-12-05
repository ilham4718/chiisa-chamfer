# encoding: UTF-8
# Chiisa Chamfer - matematika geometri murni.
# Tidak memakai kelas SketchUp sama sekali supaya bisa diuji di Ruby biasa.

module Chiisa
  module Chamfer
    # Vektor/titik sebagai array [x, y, z].
    module Vec3
      EPS = 1.0e-9

      def self.sub(a, b)
        [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
      end

      def self.add(a, b)
        [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
      end

      def self.mul(a, s)
        [a[0] * s, a[1] * s, a[2] * s]
      end

      def self.dot(a, b)
        a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
      end

      def self.cross(a, b)
        [a[1] * b[2] - a[2] * b[1],
         a[2] * b[0] - a[0] * b[2],
         a[0] * b[1] - a[1] * b[0]]
      end

      def self.len(a)
        Math.sqrt(dot(a, a))
      end

      def self.unit(a)
        l = len(a)
        return nil if l < EPS
        [a[0] / l, a[1] / l, a[2] / l]
      end

      def self.dist(a, b)
        len(sub(a, b))
      end

      def self.mid(a, b)
        [(a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5, (a[2] + b[2]) * 0.5]
      end

      def self.clamp(v, lo, hi)
        return lo if v < lo
        return hi if v > hi
        v
      end
    end

    # Alat bantu bidang & poligon.
    module PlaneMath
      # Basis 2D pada bidang dengan normal tertentu.
      def self.basis(normal)
        n = Vec3.unit(normal)
        return nil if n.nil?
        helper = n[0].abs < 0.9 ? [1.0, 0.0, 0.0] : [0.0, 1.0, 0.0]
        u = Vec3.unit(Vec3.cross(n, helper))
        return nil if u.nil?
        v = Vec3.cross(n, u)
        [u, v]
      end

      def self.project(point, origin, basis)
        d = Vec3.sub(point, origin)
        [Vec3.dot(d, basis[0]), Vec3.dot(d, basis[1])]
      end

      def self.dist_point_seg(p, a, b)
        abx = b[0] - a[0]
        aby = b[1] - a[1]
        apx = p[0] - a[0]
        apy = p[1] - a[1]
        denom = abx * abx + aby * aby
        if denom < 1.0e-18
          return Math.sqrt(apx * apx + apy * apy)
        end
        t = (apx * abx + apy * aby) / denom
        t = 0.0 if t < 0.0
        t = 1.0 if t > 1.0
        dx = apx - abx * t
        dy = apy - aby * t
        Math.sqrt(dx * dx + dy * dy)
      end

      # Titik di dalam poligon (proyeksi 2D, ray crossing).
      # Poligon cekung tetap benar. Titik yang menempel di tepi dianggap LUAR.
      def self.inside_polygon?(point, polygon, normal, tol)
        return false if polygon.nil? || polygon.size < 3
        basis = basis(normal)
        return false if basis.nil?
        origin = polygon[0]
        p = project(point, origin, basis)
        pts = polygon.map { |q| project(q, origin, basis) }

        min_d = nil
        pts.each_with_index do |a, i|
          b = pts[(i + 1) % pts.size]
          d = dist_point_seg(p, a, b)
          min_d = d if min_d.nil? || d < min_d
        end
        return false if min_d.nil? || min_d <= tol

        inside = false
        j = pts.size - 1
        i = 0
        while i < pts.size
          yi = pts[i][1]
          yj = pts[j][1]
          if (yi > p[1]) != (yj > p[1])
            xi = pts[i][0]
            xj = pts[j][0]
            x_cross = xi + (p[1] - yi) * (xj - xi) / (yj - yi)
            inside = !inside if p[0] < x_cross
          end
          j = i
          i += 1
        end
        inside
      end
    end

    # Perencanaan satu edge: cari bidang potong chamfer.
    #
    # face = { normal: [x,y,z], centroid: [x,y,z], polygon: [[x,y,z], ...] }
    # a, b = ujung-ujung edge (array 3D). d1, d2 = jarak offset (satuan internal).
    #
    # Hasil: hash dengan :ok = true + data bidang, atau :ok = false + :error.
    module EdgePlan
      MIN_ANGLE = 1.0e-3   # rad, kira-kira 0.057 derajat
      MIN_LEN   = 1.0e-6   # inci

      def self.build(a, b, face1, face2, d1, d2, tol_inside)
        len = Vec3.dist(a, b)
        return err('edge terlalu pendek') if len < MIN_LEN
        return err('jarak chamfer harus lebih besar dari nol') if d1 <= 0.0 || d2 <= 0.0

        e = Vec3.unit(Vec3.sub(b, a))
        return err('arah edge tidak terbaca') if e.nil?

        n1 = Vec3.unit(face1[:normal])
        n2 = Vec3.unit(face2[:normal])
        return err('normal permukaan tidak terbaca') if n1.nil? || n2.nil?

        # Permukaan yang saling sejajar tidak bisa di-chamfer.
        if Vec3.len(Vec3.cross(n1, n2)) < 1.0e-9
          return err('dua permukaan sejajar/rata, tidak ada sudut untuk dipotong')
        end

        # Arah "masuk ke dalam permukaan", tegak lurus edge.
        q1 = Vec3.unit(Vec3.cross(n1, e))
        q2 = Vec3.unit(Vec3.cross(n2, e))
        if q1.nil? || q2.nil?
          return err('edge sejajar normal permukaan, geometri tidak wajar')
        end
        if Vec3.dot(q1, Vec3.sub(face1[:centroid], a)) < 0.0
          q1 = Vec3.mul(q1, -1.0)
        end
        if Vec3.dot(q2, Vec3.sub(face2[:centroid], a)) < 0.0
          q2 = Vec3.mul(q2, -1.0)
        end

        p1 = Vec3.add(a, Vec3.mul(q1, d1))
        p2 = Vec3.add(a, Vec3.mul(q2, d2))

        # Cembung atau cekung. Permukaan kedua di depan bidang pertama = cekung.
        side = Vec3.dot(n1, Vec3.sub(face2[:centroid], a))
        return err('edge cekung (dalam), v0.1 hanya bisa memotong edge cembung') if side > MIN_LEN

        phi = Math.acos(Vec3.clamp(Vec3.dot(n1, n2), -1.0, 1.0))
        theta = Math::PI - phi
        if theta < MIN_ANGLE || theta > (Math::PI - MIN_ANGLE)
          return err('sudut edge terlalu landai, chamfer tidak berarti')
        end

        # Bidang potong lewat garis p1 dan p2 sejajar edge.
        nc = Vec3.unit(Vec3.cross(e, Vec3.sub(p2, p1)))
        return err('bidang potong gagal dihitung (nilai chamfer terlalu kecil?)') if nc.nil?

        mid = Vec3.mid(a, b)
        sd = Vec3.dot(nc, Vec3.sub(mid, p1))
        if sd < 0.0
          nc = Vec3.mul(nc, -1.0)
          sd = -sd
        end
        return err('bidang potong melewati edge, geometri tidak wajar') if sd < MIN_LEN

        # Titik offset harus benar-benar di dalam permukaannya.
        # Diuji di TENGAH edge: titik ujung memang boleh jatuh di sudut
        # permukaan (itu normal), yang salah kalau garis offset keluar bidang.
        p1_mid = Vec3.add(mid, Vec3.mul(q1, d1))
        p2_mid = Vec3.add(mid, Vec3.mul(q2, d2))
        unless PlaneMath.inside_polygon?(p1_mid, face1[:polygon], n1, tol_inside)
          return err('nilai chamfer terlalu besar: garis offset keluar dari permukaan 1')
        end
        unless PlaneMath.inside_polygon?(p2_mid, face2[:polygon], n2, tol_inside)
          return err('nilai chamfer terlalu besar: garis offset keluar dari permukaan 2')
        end

        area = 0.5 * d1 * d2 * Math.sin(theta)

        { ok: true,
          a: a, b: b, len: len, e: e,
          n1: n1, n2: n2, q1: q1, q2: q2,
          p1: p1, p2: p2,
          normal: nc,
          theta: theta,
          convex: true,
          area: area,
          d1: d1, d2: d2,
          width: Vec3.dist(p1, p2),
          volume: area * len }
      end

      def self.err(text)
        { ok: false, error: text }
      end
    end
  end
end
