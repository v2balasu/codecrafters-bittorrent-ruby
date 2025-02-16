class MessageTypes
  CHOKE = 0
  UNCHOKE = 1
  INTERESTED = 2
  NOT_INTERESTED = 3
  HAVE = 4
  BITFIELD = 5
  REQUEST = 6
  PIECE = 7
  CANCEL = 8
  EXTENDED = 20
end

class ExtendedMessageIDs
  HANDSHAKE = 0
end

class PeerConnection
  attr_reader :peer_id

  def supports_extensions?
    (@flags[5] & 0x10).positive?
  end

  def initialize(socket, peer_id, flags)
    @socket = socket
    @peer_id = peer_id
    @flags = flags
  end

  def read_message
    length = @socket.read(4).unpack1('N')
    type = @socket.read(1).ord
    payload = length == 1 ? nil : @socket.read(length - 1)

    if type == MessageTypes::EXTENDED
      messsage_id = payload.bytes[0]
      payload = payload.bytes[1..].pack('C*')
    end

    { type: type, payload: payload, messsage_id: messsage_id }
  end

  def read(length)
    @socket.read(length)
  end

  def send_message(type, payload = nil)
    length = 1 + (payload.nil? ? 0 : payload.bytes.length)
    msg = [length, type, payload&.bytes]
          .flatten
          .compact
          .pack('NC*')

    @socket.write(msg)
  end

  def send_extension_message(message_id, payload)
    length = 2 + payload.bytes.length
    msg = [length, MessageTypes::EXTENDED, message_id, payload.bytes]
          .flatten
          .pack('NC*')

    @socket.write(msg)
  end

  def close
    @socket.close
  end

  class << self
    def open(ip_address, port, metadata, &block)
      reserved_bytes = Array.new(8, 0)
      reserved_bytes[-3] = 16 if metadata.is_a?(MagnetUrlInfo)

      handshake = [
        19,
        'BitTorrent protocol'.bytes,
        reserved_bytes,
        metadata.info_digest.bytes,
        SecureRandom.bytes(20).bytes
      ].flatten.pack('C*')

      socket = TCPSocket.new(ip_address, port)
      socket.write(handshake)
      res = socket.read(68)

      peer_id = res[48..].unpack1('H*')
      flags = res[20...28].unpack('C*')

      conn = new(socket, peer_id, flags)

      return conn unless block

      yield conn
      conn.close
    end

    private :new
  end
end
