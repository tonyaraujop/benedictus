# frozen_string_literal: true

module Benedictus
  module SqlFormatter
    INDENT = "  "

    BLOCK_KEYWORDS = [
      "WITH RECURSIVE", "WITH",
      "SELECT DISTINCT", "SELECT",
      "FROM",
      "INNER JOIN",
      "LEFT OUTER JOIN", "LEFT JOIN",
      "RIGHT OUTER JOIN", "RIGHT JOIN",
      "FULL OUTER JOIN", "FULL JOIN",
      "CROSS JOIN", "JOIN",
      "WHERE", "GROUP BY", "ORDER BY", "HAVING",
      "LIMIT", "OFFSET",
      "UNION ALL", "UNION", "INTERSECT", "EXCEPT",
      "RETURNING"
    ].freeze

    INLINE_KEYWORDS = %w[
      ON AS AND OR NOT IN IS LIKE ILIKE BETWEEN
      NULL TRUE FALSE
      ASC DESC NULLS FIRST LAST
      USING CASE WHEN THEN ELSE END
      DISTINCT ALL ANY EXISTS INTERVAL
    ].freeze

    # ASCII placeholder delimiters chosen so they cannot appear in
    # well-formed SQL or in keyword names. Using printable ASCII keeps
    # the file text-classifiable (no control bytes).
    PLACEHOLDER_OPEN  = "[[!benedictus-mask:"
    PLACEHOLDER_CLOSE = "!]]"
    PLACEHOLDER_RE    = /\[\[!benedictus-mask:(\d+)!\]\]/

    class << self
      def format(sql)
        return "" if sql.nil? || sql.empty?

        masked, literals = mask_literals(sql.to_s)
        upcased = uppercase_keywords(masked)
        broken  = break_blocks(upcased)
        restore(broken, literals).strip
      rescue StandardError
        sql.to_s
      end

      private

      def mask_literals(sql)
        literals = []
        out = +""
        i = 0
        n = sql.length

        while i < n
          j = scan_protected_run(sql, i, n)

          if j > i
            literals << sql[i...j]
            out << "#{PLACEHOLDER_OPEN}#{literals.length - 1}#{PLACEHOLDER_CLOSE}"
            i = j
          else
            out << sql[i]
            i += 1
          end
        end

        [out, literals]
      end

      def scan_protected_run(sql, i, n)
        case sql[i]
        when "'" then scan_single_quoted(sql, i, n)
        when '"' then scan_double_quoted(sql, i, n)
        when "-" then sql[i + 1] == "-" ? (sql.index("\n", i) || n) : i
        when "/" then sql[i + 1] == "*" ? scan_block_comment(sql, i, n) : i
        when "$" then scan_dollar_quoted(sql, i, n)
        else i
        end
      end

      def scan_single_quoted(sql, i, n)
        j = i + 1
        while j < n
          if sql[j] == "'" && sql[j + 1] == "'"
            j += 2
          elsif sql[j] == "'"
            return j + 1
          else
            j += 1
          end
        end
        n
      end

      def scan_double_quoted(sql, i, n)
        j = i + 1
        while j < n
          if sql[j] == '"' && sql[j + 1] == '"'
            j += 2
          elsif sql[j] == '"'
            return j + 1
          else
            j += 1
          end
        end
        n
      end

      def scan_block_comment(sql, i, n)
        depth = 1
        j = i + 2
        while j < n && depth.positive?
          if sql[j] == "/" && sql[j + 1] == "*"
            depth += 1
            j += 2
          elsif sql[j] == "*" && sql[j + 1] == "/"
            depth -= 1
            j += 2
          else
            j += 1
          end
        end
        j
      end

      def scan_dollar_quoted(sql, i, _n)
        m = sql[i..].match(/\A\$([A-Za-z0-9_]*)\$/)
        return i unless m

        close = "$#{m[1]}$"
        j     = sql.index(close, i + m[0].length)
        return i unless j

        j + close.length
      end

      def uppercase_keywords(s)
        (BLOCK_KEYWORDS + INLINE_KEYWORDS).each do |kw|
          s = s.gsub(/\b#{Regexp.escape(kw)}\b/i, kw)
        end
        s
      end

      def break_blocks(s)
        union = BLOCK_KEYWORDS
                .sort_by { |k| -k.length }
                .map { |k| "\\b#{Regexp.escape(k)}\\b" }
                .join("|")
        re = /\s*(#{union})\s*/
        s.gsub(re) { "\n#{Regexp.last_match(1)}\n#{INDENT}" }
      end

      def restore(s, literals)
        s.gsub(PLACEHOLDER_RE) { literals[Regexp.last_match(1).to_i] }
      end
    end
  end
end
