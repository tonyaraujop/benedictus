# frozen_string_literal: true

module Benedictus
  module Adapters
    class Factory
      ADAPTER_MAP = {
        "postgresql" => "postgresql",
        "postgis" => "postgresql",
        "mysql2" => "mysql",
        "trilogy" => "mysql",
        "sqlite3" => "sqlite"
      }.freeze

      def self.create(relation)
        adapter_name = detect_adapter_name(relation)
        normalized_name = normalize_adapter_name(adapter_name)

        adapter_class = case normalized_name
                        when "postgresql"
                          require_relative "postgresql_adapter"
                          PostgresqlAdapter
                        when "mysql"
                          require_relative "mysql_adapter"
                          MysqlAdapter
                        when "sqlite"
                          require_relative "sqlite_adapter"
                          SqliteAdapter
                        else
                          raise Benedictus::UnsupportedDatabaseError,
                                "Database '#{adapter_name}' is not supported. " \
                                "Benedictus only supports PostgreSQL, MySQL, and SQLite."
                        end

        adapter_class.new(relation)
      end

      def self.detect_adapter_name(relation)
        relation.klass.connection.adapter_name.downcase
      rescue StandardError => e
        raise Benedictus::DatabaseError,
              "Could not detect database adapter: #{e.message}"
      end

      def self.normalize_adapter_name(adapter_name)
        ADAPTER_MAP.fetch(adapter_name, adapter_name)
      end
    end
  end
end
