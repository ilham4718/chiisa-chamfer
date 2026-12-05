# encoding: UTF-8
# Chiisa Chamfer - menu, toolbar, validasi seleksi.

require 'sketchup.rb'
require File.join(File.dirname(File.expand_path(__FILE__)), 'log.rb')
require File.join(File.dirname(File.expand_path(__FILE__)), 'geom.rb')
require File.join(File.dirname(File.expand_path(__FILE__)), 'chamfer.rb')
require File.join(File.dirname(File.expand_path(__FILE__)), 'dialog.rb')

module Chiisa
  module Chamfer
    FOLDER       = File.dirname(File.expand_path(__FILE__))
    PREF_SECTION = 'ChiisaChamfer'
    VERSION_TEXT = '0.3.2'

    def self.pref(name, default)
      value = nil
      begin
        value = Sketchup.read_default(PREF_SECTION, name, default)
      rescue StandardError
        value = default
      end
      value.nil? ? default : value
    end

    def self.set_pref(name, value)
      begin
        Sketchup.write_default(PREF_SECTION, name, value)
      rescue StandardError
        nil
      end
    end

    def self.defaults
      soften = pref('soften', false)
      { mode: pref('mode', 'equal').to_s,
        d1: pref('d1', 5.0).to_f,
        d2: pref('d2', 10.0).to_f,
        angle: pref('angle', 45.0).to_f,
        soften: (soften == true || soften.to_s == 'true') }
    end

    # Info konteks dari edge yang dipilih. Mendukung group/component
    # maupun geometri lepas di ruang model.
    def self.context_info(edges)
      entities = nil
      instance = nil
      shared = 1

      edges.each do |edge|
        parent = edge.parent
        if parent.is_a?(Sketchup::Model)
          context = parent.entities
          inst = nil
          count = 1
        else
          defn = definition_of(parent)
          if defn.nil?
            return { error: 'Konteks edge tidak dikenali (bukan group/component).' }
          end
          context = defn.entities
          inst = defn.instances.first
          count = shared_count(defn)
        end

        if entities.nil?
          entities = context
          instance = inst
          shared = count
        elsif !entities.equal?(context)
          return { error: 'Edge yang dipilih berasal dari group/ruang berbeda. ' \
                          'Chamfer satu objek per operasi.' }
        else
          shared = count if count > shared
        end
      end

      { entities: entities, instance: instance, edges: edges,
        shared: shared, solid: Sketch.region_solid?(edges) }
    end

    # Entity#parent bisa mengembalikan ComponentDefinition, Group, atau Model.
    # Yang kita butuh definisinya, karena geometri diedit di definisi.
    def self.definition_of(parent)
      return nil if parent.nil?
      return nil if parent.is_a?(Sketchup::Model)
      if parent.is_a?(Sketchup::Group) || parent.is_a?(Sketchup::ComponentInstance)
        return parent.definition
      end
      # ComponentDefinition: punya instances + entities.
      # Jangan cek manifold? — method itu baru ada di SketchUp 2026.2.
      if parent.respond_to?(:instances) && parent.respond_to?(:entities)
        return parent
      end
      nil
    end

    # Berapa instance yang akan ikut berubah kalau definisi ini diedit.
    def self.shared_count(defn, depth = 0)
      count = defn.instances.size
      return count if depth > 6

      defn.instances.each do |instance|
        parent = instance.parent
        next unless parent.respond_to?(:instances)
        nested = shared_count(parent, depth + 1)
        count = nested if nested > count
      end
      count
    end

    def self.start
      model = Sketchup.active_model
      if model.nil?
        UI.messagebox('Belum ada model yang terbuka.')
        return
      end

      selection = model.selection
      edges = selection.grep(Sketchup::Edge)
      Log.write(format('start: seleksi %d entitas, %d edge', selection.size, edges.size))
      if edges.empty?
        containers = selection.grep(Sketchup::Group) + selection.grep(Sketchup::ComponentInstance)
        Log.write(format('start: tidak ada edge, %d group/component terpilih', containers.size))
        if containers.size == 1
          UI.messagebox("Yang terpilih itu group-nya, bukan edge.\n\n" \
                        'Klik dua kali group itu sampai masuk ke dalamnya ' \
                        '(tepi group jadi hitam tipis), lalu klik satu edge. ' \
                        'Setelah garisnya biru, jalankan Chiisa Chamfer lagi.')
        else
          UI.messagebox("Pilih edge yang mau di-chamfer dulu.\n\n" \
                        'Edge itu garis batas antara dua permukaan. Kalau yang ' \
                        'terpilih masih group-nya, klik dua kali dulu untuk masuk ' \
                        'ke dalam group, baru klik edge-nya.')
        end
        return
      end

      info = context_info(edges)
      if info[:error]
        Log.write('start: konteks ditolak: ' + info[:error])
        UI.messagebox(info[:error])
        return
      end
      Log.write(format('start: konteks ok, solid=%s, shared=%d, %d edge',
                       info[:solid] ? 'ya' : 'tidak', info[:shared], edges.size))

      Dialog.open(info, defaults)
    end

    def self.run_selftest
      Selftest.run
    rescue StandardError => error
      UI.messagebox('Self test error: ' + error.message.to_s)
    end

    def self.demo
      Demo.run
    rescue StandardError => error
      UI.messagebox('Contoh gagal: ' + error.message.to_s)
    end

    # Jalur tanpa dialog: langsung UI.inputbox. Dipakai kalau HtmlDialog
    # bermasalah di mesin user.
    def self.start_simple
      model = Sketchup.active_model
      if model.nil?
        UI.messagebox('Belum ada model yang terbuka.')
        return
      end

      edges = model.selection.grep(Sketchup::Edge)
      Log.write(format('start_simple: %d edge', edges.size))
      if edges.empty?
        UI.messagebox('Pilih satu edge di dalam group dulu (klik dua kali masuk group).')
        return
      end

      info = context_info(edges)
      if info[:error]
        Log.write('start_simple: ' + info[:error])
        UI.messagebox(info[:error])
        return
      end

      Dialog.open_inputbox(info, defaults)
    rescue StandardError => error
      Log.write('start_simple error: ' + error.message.to_s)
      UI.messagebox('Gagal: ' + error.message.to_s)
    end

    def self.about_text
      [
        'Chiisa Chamfer v' + VERSION_TEXT,
        '',
        'Chamfer edge ala Inventor untuk SketchUp.',
        '',
        'Cara pakai:',
        '1. Pilih satu edge pada geometri solid (group/component atau lepas).',
        '2. Klik Chiisa Chamfer.',
        '3. Pilih mode:',
        '   Sama      : satu nilai jarak untuk kedua sisi (~45 derajat).',
        '   2 jarak   : d1 dan d2 berbeda, bisa ditukar sisinya.',
        '   Jarak+sdt : d1 lalu sudut dari permukaan 1 (d2 dihitung).',
        '4. Apply.',
        '',
        'Dialog bisa dipakai berulang: pilih edge lain, lalu Apply lagi.',
        'Tidak perlu ditutup.',
        '',
        'Rim tertutup (lingkaran penuh di ujung silinder/pipa, atau seluruh',
        'tepi atas balok) otomatis di-chamfer sekelilingnya, bukan per edge.',
        '',
        'Kalau mau lihat contoh jadi: Extensions > Chiisa Chamfer > Buat Contoh.',
        'Kubus uji ber-chamfer ditinggal di model supaya bisa diputar dan dilihat.',
        '',
        'Batas v0.1:',
        '- Satu arah per operasi. Edge bersebelahan di satu sudut ditolak.',
        '- Edge cekung (dalam) dan edge lengkung belum didukung.',
        '- Hanya solid tertutup (manifold).',
        '- Hasil dicek otomatis: kalau volume tidak sesuai perkiraan,',
        '  operasi dibatalkan (Undo tetap aman).',
        '',
        'Nilai selalu dalam mm.'
      ].join("\n")
    end

    unless file_loaded?(__FILE__)
      require File.join(FOLDER, 'selftest.rb')

      command = UI::Command.new('Chamfer') { Chiisa::Chamfer.start }
      small = File.join(FOLDER, 'icons', 'chamfer24.png')
      large = File.join(FOLDER, 'icons', 'chamfer32.png')
      begin
        command.small_icon = small if File.exist?(small)
        command.large_icon = large if File.exist?(large)
      rescue StandardError
        nil
      end
      command.tooltip = 'Chamfer edge ala Inventor: sama, 2 jarak, atau jarak+sudut'
      command.status_bar_text = 'Pilih edge di dalam group solid, lalu jalankan Chiisa Chamfer.'
      command.menu_text = 'Chamfer Edge'

      toolbar = UI::Toolbar.new('Chiisa Chamfer')
      toolbar.add_item(command)
      begin
        toolbar.restore
      rescue StandardError
        nil
      end

      submenu = UI.menu('Extensions').add_submenu('Chiisa Chamfer')
      submenu.add_item(command)
      submenu.add_item('Chamfer (tanpa dialog)') { Chiisa::Chamfer.start_simple }
      submenu.add_item('Buat Contoh') { Chiisa::Chamfer.demo }
      submenu.add_item('Self Test') { Chiisa::Chamfer.run_selftest }
      submenu.add_item('Lihat Log') do
        UI.messagebox('Log: ' + Chiisa::Chamfer::Log.path + "\n\n" + Chiisa::Chamfer::Log.tail(30))
      end
      submenu.add_separator
      submenu.add_item('Cara pakai') { UI.messagebox(Chiisa::Chamfer.about_text) }

      file_loaded(__FILE__)
    end
  end
end
