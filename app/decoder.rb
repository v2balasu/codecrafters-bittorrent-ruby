class Decoder
  DECODE_INT_REGEX = /i(?<int>-?\d+)e/

  class << self
    def execute(bencoded_value)
      decode(bencoded_value, 0).first
    end

    private

    def decode(bencoded_value, offset)
      bencode_type_id = bencoded_value[offset].chr

      case bencode_type_id
      when 'i'
        decode_int(bencoded_value, offset)
      when 'l'
        decode_list(bencoded_value, offset)
      when 'd'
        decode_dict(bencoded_value, offset)
      else
        decode_str(bencoded_value, offset)
      end
    end

    def decode_int(value, offset)
      end_idx = value.index('e', offset)
      raise ArgumentError, 'Invalid Integer' unless end_idx

      match = DECODE_INT_REGEX.match(value[offset..end_idx])
      raise ArgumentError, 'Invalid Integer' unless match

      match_val = match['int']
      raise ArgumentError, 'Leading Zeros Not Allowed' if match_val.length > 1 && match_val[0] == '0'

      [match_val.to_i, end_idx + 1]
    end

    def decode_str(value, offset)
      start_idx = value.index(':', offset)
      raise ArgumentError, 'Invalid encoded value' unless start_idx

      length = value[offset...start_idx]
      raise ArgumentError, 'Invalid string length' unless length.match?(/\d+/)

      offset = (start_idx + 1 + length.to_i)
      str = value[start_idx + 1...offset]

      [str, offset]
    end

    def decode_list(value, offset)
      list = []
      offset += 1
      while value[offset] != 'e' || offset >= value.length
        item, offset = decode(value, offset)
        list << item
      end

      raise ArgumentError, 'Invalid List' unless value[offset] == 'e'

      [list, offset + 1]
    end

    def decode_dict(value, offset)
      dict = {}
      offset += 1
      dict_key = nil

      while value[offset] != 'e' || offset >= value.length
        if dict_key.nil?
          dict_key, offset = decode(value, offset)
        else
          dict_val, offset = decode(value, offset)
          dict[dict_key] = dict_val
          dict_key = nil
        end
      end

      raise ArgumentError, 'Invalid Dictionary' unless value[offset] == 'e'

      [dict, offset + 1]
    end
  end
end
