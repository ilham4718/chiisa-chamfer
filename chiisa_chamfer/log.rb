# encoding: UTF-8
# Chiisa Chamfer - log ringkas ke file, supaya kalau ada yang gagal
# di SketchUp user, penyebabnya bisa dibaca tanpa menebak.

module Chiisa
  module Chamfer
    module Log
      def self.path
        base = ENV['TEMP'] || ENV['TMP'] || '.'
        File.join(base, 'chiisa_chamfer.log')
      end

      def self.write(text)
        stamp = Time.now.strftime('%Y-%m-%d %H:%M:%S')
        begin
          File.open(path, 'a') { |handle| handle.puts('[' + stamp + '] ' + text.to_s) }
        rescue StandardError
          nil
        end
        nil
      end

      def self.tail(lines = 25)
        return 'Belum ada catatan log.' unless File.exist?(path)
        all = File.readlines(path)
        return all.join if all.size <= lines
        all.last(lines).join
      rescue StandardError => error
        'Log tidak terbaca: ' + error.message.to_s
      end

      def self.reset
        begin
          File.delete(path) if File.exist?(path)
        rescue StandardError
          nil
        end
      end
    end
  end
end
