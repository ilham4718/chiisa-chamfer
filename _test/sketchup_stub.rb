# encoding: UTF-8
# Stub minimal SketchUp supaya loader / main / dialog bisa di-require
# di Ruby biasa untuk uji bebas SketchUp.

module Geom
  class Vector3d
    attr_reader :x, :y, :z
    def initialize(x = 0.0, y = 0.0, z = 0.0)
      @x = x.to_f
      @y = y.to_f
      @z = z.to_f
    end
    def length
      Math.sqrt(@x * @x + @y * @y + @z * @z)
    end
    def to_a
      [@x, @y, @z]
    end
  end

  class Point3d
    attr_reader :x, :y, :z
    def initialize(x = 0.0, y = 0.0, z = 0.0)
      @x = x.to_f
      @y = y.to_f
      @z = z.to_f
    end
    def to_a
      [@x, @y, @z]
    end
  end

  class Transformation
    def self.new(*_args)
      Object.new
    end
  end
end

module Sketchup
  class Model; end
  class Group; end
  class ComponentInstance; end
  class ComponentDefinition; end
  class Edge; end
  class Face; end
  class Vertex; end
  class Entities; end

  def self.active_model
    nil
  end

  def self.read_default(_section, _name, default = nil)
    default
  end

  def self.write_default(_section, _name, _value)
    true
  end

  def self.status_text=(_text)
    true
  end

  def self.register_extension(_extension, _load_now = false)
    true
  end
end

module Kernel
  def file_loaded?(_path)
    false
  end

  def file_loaded(_path)
    true
  end
end

class SketchupExtension
  attr_accessor :description, :version, :creator, :copyright

  def initialize(_name = nil, _path = nil)
    @description = ''
    @version = ''
  end
end

module UI
  class Command
    attr_accessor :small_icon, :large_icon, :tooltip, :status_bar_text, :menu_text

    def initialize(_name = nil, &block)
      @block = block
    end

    def call
      @block.call if @block
    end
  end

  class Menu
    attr_reader :items

    def initialize(_name = nil)
      @items = []
    end

    def add_item(item = nil, &_block)
      @items << item
      item
    end

    def add_separator
      true
    end

    def add_submenu(name)
      submenu = UI::Menu.new(name)
      @items << submenu
      submenu
    end
  end

  class Toolbar
    attr_reader :items

    def initialize(_name = nil)
      @items = []
    end

    def add_item(item)
      @items << item
      item
    end

    def restore
      true
    end
  end

  def self.menu(name = 'Extensions')
    @menus ||= {}
    @menus[name] ||= UI::Menu.new(name)
  end

  def self.messagebox(_text, _type = 0)
    1
  end

  def self.beep
    true
  end

  def self.inputbox(_prompts, _values, _title = nil)
    false
  end
end
