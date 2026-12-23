# frozen_string_literal: true

module ::SoraeTournaments
  # A filter may list multiple species; a recorded catch must name one species.
  # Exact normalized names, not substring matching or guessed synonyms.
  module SpeciesMatch
    def self.names(value)
      value.to_s.unicode_normalize(:nfc).downcase.split(/[,;\n\r\/|]+/).map do |part|
        part.gsub(/[[:space:]]+/, " ").strip
      end.reject(&:empty?).uniq
    end

    def self.known?(value)
      names(value).length == 1 && names(value).first != "chưa ghi loại cá"
    end

    def self.allowed?(filter, species)
      list = names(filter)
      list.empty? || (known?(species) && list.include?(names(species).first))
    end
  end
end
