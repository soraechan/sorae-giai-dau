# frozen_string_literal: true

module ::SoraeTournaments
  class Engine < ::Rails::Engine
    engine_name PLUGIN_NAME
    isolate_namespace SoraeTournaments
  end
end
