class Encoder
  class << self
    def execute(obj)
      buffer = ''
      encode(obj, buffer)
      buffer
    end

    def encode(obj, buffer)
      case obj
      when Hash
        encode_dict(obj, buffer)
      when Array
        encode_list(obj, buffer)
      when Integer
        buffer << "i#{obj}e"
      when String
        buffer << "#{obj.length}:#{obj}"
      else
        raise "Unsupported Type: #{obj.class}"
      end
    end

    def encode_dict(obj, buffer)
      buffer << 'd'

      sorted_keys = obj.keys
      sorted_keys.sort!

      sorted_keys.each do |key|
        buffer << encode(key.to_s, '')
        buffer << encode(obj[key], '')
      end

      buffer << 'e'
    end

    def encode_list(obj, buffer)
      buffer << 'l'

      obj.each { |item| buffer << encode(item, '') }

      buffer << 'e'
    end
  end
end
