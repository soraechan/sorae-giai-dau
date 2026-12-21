# frozen_string_literal: true

# name: sorae-giai-dau
# about: Giải đấu câu cá Sorae – nhiều hạng mục trao giải, quản lý ca câu và LIVE
# version: 0.1.6
# authors: Sorae.vn

enabled_site_setting :sorae_giai_dau_bat
register_asset "stylesheets/sorae-giai-dau.scss"
register_svg_icon "trophy"

module ::SoraeTournaments
  PLUGIN_NAME = "sorae-giai-dau"
end

require_relative "lib/sorae_tournaments/engine"
