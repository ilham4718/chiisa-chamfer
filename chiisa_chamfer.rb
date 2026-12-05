# encoding: UTF-8
# Chiisa Chamfer - chamfer edge ala Inventor untuk SketchUp.
# Loader utama. Semua logika ada di folder chiisa_chamfer/.

require 'sketchup.rb'
require 'extensions.rb'

module Chiisa
  module Chamfer
    PLUGIN_ROOT = File.dirname(File.expand_path(__FILE__))
    MAIN_FILE   = File.join(PLUGIN_ROOT, 'chiisa_chamfer', 'main.rb')

    unless file_loaded?(__FILE__)
      extension = SketchupExtension.new('Chiisa Chamfer', MAIN_FILE)
      extension.description = 'Chamfer edge ala Inventor: jarak sama, dua jarak, ' \
                              'atau jarak + sudut. Hasil dicek volume sebelum ' \
                              'disimpan; kalau meleset, operasi dibatalkan.'
      extension.version     = '0.3.2'
      extension.creator     = 'Chiisa'
      extension.copyright   = '2026'
      Sketchup.register_extension(extension, true)
      file_loaded(__FILE__)
    end
  end
end
