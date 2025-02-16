class Decoder
  class << self
    def execute(stream, offset = 0)
      decode(stream, offset).first
    end

    private

    def decode(stream, offset)
      stream.seek(offset)
      bencode_type_id = stream.read(1) # stream[offset].chr

      value, offset = case bencode_type_id
                      when 'i'
                        decode_int(stream, offset + 1)
                      when 'l'
                        decode_list(stream, offset + 1)
                      when 'd'
                        decode_dict(stream, offset + 1)
                      else
                        decode_str(stream, offset)
                      end
      [value, offset]
    end

    def decode_int(stream, offset)
      stream.seek(offset)

      int_bytes = []
      byte = nil
      loop do
        byte = stream.read(1)
        break if byte == 'e' || byte.nil?

        int_bytes << byte.ord
      end

      raise ArgumentError, 'Invalid Integer' unless byte

      int_val = int_bytes.pack('c*').to_i

      [int_val, stream.pos]
    end

    def decode_str(stream, offset)
      stream.seek(offset)
      length_bytes = []

      byte = nil
      loop do
        byte = stream.read(1)
        break if byte == ':' || byte.nil?

        length_bytes << byte.ord
      end

      raise ArgumentError, 'Invalid encoded value' unless byte

      length = length_bytes.pack('c*').to_i
      str = stream.read(length)

      [str, stream.pos]
    end

    def decode_list(stream, offset)
      list = []

      loop do
        stream.seek(offset)
        break if ['e', nil].include?(stream.read(1))

        item, offset = decode(stream, offset)
        list << item
      end

      [list, stream.pos]
    end

    def decode_dict(stream, offset)
      dict = {}
      dict_key = nil

      loop do
        stream.seek(offset)
        break if ['e', nil].include?(stream.read(1))

        if dict_key.nil?
          dict_key, offset = decode(stream, offset)
        else
          dict_val, offset = decode(stream, offset)
          dict[dict_key.to_sym] = dict_val
          dict_key = nil
        end
      end

      [dict, stream.pos]
    end
  end
end
