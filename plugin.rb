# frozen_string_literal: true

# name: sorae-giai-dau
# about: SORAE TRỰC TIẾP – giải câu, sự kiện Rung, tặng quà và quản lý hồ
# version: 0.1.48.1.1
# authors: Sorae.vn

enabled_site_setting :sorae_giai_dau_bat
register_asset "stylesheets/sorae-giai-dau.scss"
register_svg_icon "trophy"

module ::SoraeTournaments
  PLUGIN_NAME = "sorae-giai-dau"
  MANAGER_PROTOCOL = 4
end

require_relative "lib/sorae_tournaments/engine"

after_initialize do
  require_relative "app/jobs/scheduled/sorae_recurring_programs"
  require_relative "app/jobs/scheduled/sorae_purge_trash"
end
