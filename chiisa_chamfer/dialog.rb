# encoding: UTF-8
# Chiisa Chamfer - dialog pengaturan.
# Dialog TIDAK menyimpan daftar edge: setiap Apply membaca seleksi saat itu,
# jadi bisa dipakai berulang tanpa menutup dialog.
# Fallback UI.inputbox kalau HtmlDialog tidak tersedia.

require 'json'
require File.join(File.dirname(File.expand_path(__FILE__)), 'log.rb')

module Chiisa
  module Chamfer
    module Dialog
      @dialog = nil

      def self.open(info, defaults)
        unless defined?(UI::HtmlDialog)
          return open_inputbox(info, defaults)
        end

        close
        @dialog = UI::HtmlDialog.new(
          dialog_title: 'Chiisa Chamfer',
          preferences_key: 'ChiisaChamferDialog',
          scrollable: false,
          resizable: false,
          width: 380,
          height: 440,
          style: UI::HtmlDialog::STYLE_DIALOG
        )
        @dialog.set_html(html(info, defaults))

        @dialog.add_action_callback('apply') do |_action, args|
          handle_apply(args)
        end
        @dialog.add_action_callback('refresh') do |_action, _args|
          push_selection
        end
        @dialog.add_action_callback('close') do |_action, _args|
          close
        end
        @dialog.set_on_closed { @dialog = nil }
        @dialog.show
        Log.write('dialog: dibuka, ' + info[:edges].size.to_s + ' edge')
      rescue StandardError => error
        Log.write('dialog: gagal dibuka: ' + error.message.to_s)
        UI.messagebox('Dialog gagal dibuka (' + error.message.to_s +
                      '). Pakai mode inputbox ya.')
        open_inputbox(info, defaults)
      end

      def self.close
        return if @dialog.nil?
        begin
          @dialog.close
        rescue StandardError
          nil
        end
        @dialog = nil
      end

      def self.push_selection
        model = Sketchup.active_model
        count = 0
        if model
          model.selection.each do |entity|
            count += 1 if entity.is_a?(Sketchup::Edge)
          end
        end
        script(@dialog, 'ChiisaSelection(' + count.to_s + ');')
      end

      def self.handle_apply(text)
        begin
          raw = JSON.parse(text.to_s)
        rescue StandardError
          Log.write('apply: data dialog tidak terbaca')
          return send_result(ok: false, error: 'Data dari dialog tidak terbaca.')
        end

        params = { mode: raw['mode'].to_s,
                   d1: raw['d1'].to_f,
                   d2: raw['d2'].to_f,
                   angle: raw['angle'].to_f,
                   flip: raw['flip'] ? true : false,
                   soften: raw['soften'] ? true : false }

        model = Sketchup.active_model
        return send_result(ok: false, error: 'Belum ada model yang terbuka.') if model.nil?

        # Seleksi dibaca ulang di sini: dialog boleh terbuka terus.
        edges = []
        model.selection.each do |entity|
          edges << entity if entity.is_a?(Sketchup::Edge)
        end
        if edges.empty?
          return send_result(ok: false,
                             error: 'Belum ada edge yang dipilih. Klik satu edge di model, lalu Apply lagi.',
                             selection: 0)
        end

        info = Chiisa::Chamfer.context_info(edges)
        if info[:error]
          Log.write('apply: konteks ditolak: ' + info[:error])
          return send_result(ok: false, error: info[:error], selection: edges.size)
        end

        Log.write(format('apply: mode=%s d1=%.2f d2=%.2f angle=%.2f flip=%s soften=%s, %d edge',
                         params[:mode], params[:d1], params[:d2], params[:angle],
                         params[:flip] ? 'ya' : 'tidak', params[:soften] ? 'ya' : 'tidak',
                         edges.size))

        result = Sketch.run(info[:entities], info[:instance], edges, params)

        if result[:ok]
          Chiisa::Chamfer.set_pref('mode', params[:mode])
          Chiisa::Chamfer.set_pref('d1', params[:d1])
          Chiisa::Chamfer.set_pref('d2', params[:d2])
          Chiisa::Chamfer.set_pref('angle', params[:angle])
          Chiisa::Chamfer.set_pref('soften', params[:soften])
          Log.write(format('apply: sukses %d edge, %d potongan, potong %.1f mm3',
                           result[:edges], result[:runs], result[:removed_mm3]))
          result[:selection] = 0
          return send_result(result)
        end

        Log.write('apply: gagal: ' + result[:error].to_s)
        result[:selection] = edges.size
        begin
          UI.beep
        rescue StandardError
          nil
        end
        send_result(result)
      end

      def self.script(dialog, code)
        return if dialog.nil?
        begin
          dialog.execute_script(code)
        rescue StandardError
          nil
        end
      end

      def self.send_result(result)
        return result if @dialog.nil?
        payload = result[:ok] ? result : { ok: false, error: result[:error], selection: result[:selection] }
        script(@dialog, 'ChiisaResult(' + payload.to_json + ');')
        result
      end

      def self.open_inputbox(info, defaults)
        prompts = ['Mode (equal / two / angle)', 'Chamfer 1 (mm)',
                   'Chamfer 2 (mm, mode two)', 'Sudut (derajat, mode angle)']
        values = [defaults[:mode], defaults[:d1], defaults[:d2], defaults[:angle]]
        result = UI.inputbox(prompts, values, 'Chiisa Chamfer')
        return nil if result == false

        params = { mode: result[0].to_s, d1: result[1].to_f,
                   d2: result[2].to_f, angle: result[3].to_f,
                   flip: false, soften: false }
        Log.write(format('inputbox: mode=%s d1=%.2f d2=%.2f angle=%.2f',
                         params[:mode], params[:d1], params[:d2], params[:angle]))
        outcome = Sketch.run(info[:entities], info[:instance], info[:edges], params)
        if outcome[:ok]
          Log.write(format('inputbox: sukses %d edge, potong %.1f mm3',
                           outcome[:edges], outcome[:removed_mm3]))
          UI.messagebox(format("Chamfer jadi: %d edge, %d grup.\nVolume terpotong %.1f mm3 (perkiraan %.1f mm3).",
                               outcome[:edges], outcome[:runs],
                               outcome[:removed_mm3], outcome[:expected_mm3]))
        else
          Log.write('inputbox: gagal: ' + outcome[:error].to_s)
          UI.messagebox(outcome[:error])
        end
        outcome
      end

      def self.html(info, defaults)
        warning = ''
        warning = 'Definisi group dipakai ' + info[:shared].to_s + ' instance. Semua instance ikut berubah.' if info[:shared].to_i > 1
        warning = 'Bagian ini bukan solid tertutup. Chamfer akan ditolak.' unless info[:solid]

        lines = []
        lines << '<!DOCTYPE html><html><head><meta charset="utf-8">'
        lines << '<style>'
        lines << 'html,body{margin:0;padding:0;height:100%;}'
        lines << 'body{font-family:"Segoe UI",system-ui,sans-serif;font-size:12px;color:#20242b;background:#f4f5f7;'
        lines << '-webkit-user-select:none;user-select:none;padding:12px;box-sizing:border-box;}'
        lines << 'h1{font-size:14px;margin:0 0 2px 0;letter-spacing:.2px;}'
        lines << '.sub{color:#6b7280;font-size:11px;margin-bottom:10px;display:flex;align-items:center;gap:4px;}'
        lines << '.mini{border:1px solid #c9ced6;background:#fff;border-radius:4px;cursor:pointer;'
        lines << 'font-size:11px;line-height:1;padding:2px 5px;color:#3a4048;}'
        lines << '.warn{background:#fff4e5;border:1px solid #f0c36d;color:#7a4b00;padding:6px 8px;border-radius:5px;'
        lines << 'font-size:11px;line-height:1.35;margin-bottom:10px;}'
        lines << '.warn:empty{display:none;}'
        lines << '.modes{display:flex;gap:4px;margin-bottom:10px;}'
        lines << '.modes button{flex:1;padding:6px 2px;border:1px solid #c9ced6;background:#fff;border-radius:5px;'
        lines << 'font-size:11px;cursor:pointer;color:#3a4048;}'
        lines << '.modes button.on{background:#2f6feb;border-color:#2f6feb;color:#fff;font-weight:600;}'
        lines << '.row{display:flex;align-items:center;justify-content:space-between;margin-bottom:7px;}'
        lines << '.row label{color:#3a4048;}'
        lines << 'input[type=number]{width:92px;padding:4px 6px;border:1px solid #c9ced6;border-radius:4px;'
        lines << 'font-size:12px;text-align:right;background:#fff;}'
        lines << '.chk{display:flex;align-items:center;gap:6px;margin:10px 0 0 0;color:#3a4048;}'
        lines << '.chk input{margin:0;}'
        lines << '.status{margin-top:10px;font-size:11px;line-height:1.45;min-height:42px;}'
        lines << '.status.err{color:#b42318;font-weight:600;}'
        lines << '.status.ok{color:#067647;}'
        lines << '.actions{position:absolute;left:12px;right:12px;bottom:12px;display:flex;gap:6px;}'
        lines << '.actions button{flex:1;padding:7px 0;border-radius:5px;border:1px solid #c9ced6;background:#fff;'
        lines << 'font-size:12px;cursor:pointer;color:#3a4048;}'
        lines << '.actions button.go{background:#2f6feb;border-color:#2f6feb;color:#fff;font-weight:600;}'
        lines << '</style></head><body>'
        lines << '<h1>Chiisa Chamfer</h1>'
        lines << '<div class="sub"><span id="count">' + info[:edges].size.to_s + ' edge</span>'
        lines << '&middot; nilai dalam mm'
        lines << '<button class="mini" title="Perbarui jumlah edge terpilih" onclick="refreshSel()">&#8635;</button></div>'
        lines << '<div class="warn">' + warning + '</div>'
        lines << '<div class="modes">'
        lines << '<button data-mode="equal" onclick="setMode(\'equal\')">Sama</button>'
        lines << '<button data-mode="two" onclick="setMode(\'two\')">2 jarak</button>'
        lines << '<button data-mode="angle" onclick="setMode(\'angle\')">Jarak+sdt</button>'
        lines << '</div>'
        lines << '<div class="row"><label>Chamfer 1</label><input id="d1" type="number" min="0.01" step="0.5"></div>'
        lines << '<div class="row" id="row2"><label>Chamfer 2</label><input id="d2" type="number" min="0.01" step="0.5"></div>'
        lines << '<div class="row" id="rowA"><label>Sudut (derajat)</label><input id="angle" type="number" min="1" max="89" step="1"></div>'
        lines << '<label class="chk"><input id="flip" type="checkbox"> Tukar sisi (d1 &harr; d2)</label>'
        lines << '<label class="chk"><input id="soften" type="checkbox"> Haluskan rusuk chamfer</label>'
        lines << '<div id="status" class="status"></div>'
        lines << '<div class="actions">'
        lines << '<button id="cancel" onclick="askClose()">Tutup</button>'
        lines << '<button id="apply" class="go" onclick="sendApply()">Apply</button>'
        lines << '</div>'
        lines << '<script>'
        lines << 'var state={mode:"' + defaults[:mode].to_s + '",d1:' + defaults[:d1].to_f.to_s +
                 ',d2:' + defaults[:d2].to_f.to_s + ',angle:' + defaults[:angle].to_f.to_s +
                 ',flip:false,soften:' + (defaults[:soften] ? 'true' : 'false') + '};'
        lines << 'var busy=false;'
        lines << 'function setMode(m){state.mode=m;'
        lines << 'var bs=document.querySelectorAll(".modes button");'
        lines << 'for(var i=0;i<bs.length;i++){bs[i].className=(bs[i].getAttribute("data-mode")===m)?"on":"";}'
        lines << 'var two=(m==="two"),ang=(m==="angle");'
        lines << 'document.getElementById("row2").style.display=two?"flex":"none";'
        lines << 'document.getElementById("rowA").style.display=ang?"flex":"none";'
        lines << 'document.getElementById("flip").parentNode.style.display=(m==="equal")?"none":"flex";}'
        lines << 'function read(){state.d1=parseFloat(document.getElementById("d1").value)||0;'
        lines << 'state.d2=parseFloat(document.getElementById("d2").value)||0;'
        lines << 'state.angle=parseFloat(document.getElementById("angle").value)||0;'
        lines << 'state.flip=document.getElementById("flip").checked;'
        lines << 'state.soften=document.getElementById("soften").checked;}'
        lines << 'function sendApply(){if(busy)return;read();'
        lines << 'var s=document.getElementById("status");s.className="status";s.textContent="Memotong...";'
        lines << 'busy=true;document.getElementById("apply").disabled=true;'
        lines << 'try{if(typeof sketchup==="undefined"||typeof sketchup.apply!=="function")' +
                 'throw new Error("sketchup.apply tidak tersedia");'
        lines << 'sketchup.apply(JSON.stringify(state));}catch(e){'
        lines << 'busy=false;document.getElementById("apply").disabled=false;'
        lines << 's.className="status err";s.textContent="Callback gagal: "+e;} }'
        lines << 'function ChiisaSelection(n){'
        lines << 'document.getElementById("count").textContent=n+" edge";}'
        lines << 'function ChiisaResult(r){busy=false;'
        lines << 'var s=document.getElementById("status");'
        lines << 'var b=document.getElementById("apply");'
        lines << 'if(r&&r.ok){s.className="status ok";'
        lines << 's.innerHTML="Selesai: "+r.edges+" edge, "+r.runs+" potongan.<br>Volume terpotong "+'
        lines << 'r.removed_mm3.toFixed(1)+" mm3 (perkiraan "+r.expected_mm3.toFixed(1)+" mm3)."+'
        lines << '((r.note)?"<br>"+r.note:"")+"<br>Pilih edge lain, lalu Apply lagi.";'
        lines << 'document.getElementById("count").textContent="siap";'
        lines << 'b.disabled=false;}'
        lines << 'else{s.className="status err";s.textContent=(r&&r.error)?r.error:"Gagal.";'
        lines << 'b.disabled=false;}'
        lines << 'if(r&&typeof r.selection==="number"){'
        lines << 'document.getElementById("count").textContent=r.selection+" edge";}}'
        lines << 'function refreshSel(){try{sketchup.refresh("");}catch(e){}}'
        lines << 'function askClose(){try{sketchup.close("");}catch(e){} }'
        lines << 'document.getElementById("d1").value=state.d1;'
        lines << 'document.getElementById("d2").value=state.d2;'
        lines << 'document.getElementById("angle").value=state.angle;'
        lines << 'document.getElementById("soften").checked=state.soften;'
        lines << 'setMode(state.mode);'
        lines << 'if(typeof sketchup==="undefined"||typeof sketchup.apply!=="function"){'
        lines << 'var st=document.getElementById("status");'
        lines << 'st.className="status err";'
        lines << 'st.textContent="Jembatan dialog ke Ruby tidak tersedia di versi ini. ' +
                 'Tutup dialog, lalu pakai menu Chiisa Chamfer > Chamfer (tanpa dialog).";'
        lines << '}'
        lines << '</script></body></html>'
        lines.join("\n")
      end
    end
  end
end
