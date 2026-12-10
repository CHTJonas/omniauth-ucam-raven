require 'minitest/autorun'
require 'rack'
require 'logger'
require 'tmpdir'
require 'openssl'
require 'omniauth-ucam-raven'

OmniAuth.config.logger = Logger.new(IO::NULL)

module RavenTestHelper
  CALLBACK_URL = 'http://example.org/auth/ucam-raven/callback'.freeze
  KEY_ID = '901'.freeze

  # A throwaway RSA key pair for the WLS signing key.
  def self.wls_key
    @wls_key ||= OpenSSL::PKey::RSA.new(2048)
  end

  def setup
    @keys_dir = Dir.mktmpdir
    File.write(File.join(@keys_dir, KEY_ID), RavenTestHelper.wls_key.public_key.to_pem)
    @previous_validation_phase = OmniAuth.config.request_validation_phase
    @previous_on_failure = OmniAuth.config.on_failure
    # The request phase is a POST protected by OmniAuth's CSRF check, which
    # needs a Rails/Rack session token. That check isn't under test here.
    OmniAuth.config.request_validation_phase = nil
    OmniAuth.config.on_failure = ->(env) { [401, {}, ["failure:#{env['omniauth.error.type']}"]] }
  end

  def teardown
    OmniAuth.config.request_validation_phase = @previous_validation_phase
    OmniAuth.config.on_failure = @previous_on_failure
    FileUtils.remove_entry(@keys_dir)
  end

  # A Rack app that mounts the strategy and echoes the resulting auth hash.
  def app(**options)
    keys_dir = @keys_dir
    Rack::Builder.new do
      use OmniAuth::Strategies::UcamRaven, keys_dir, **options
      run ->(env) { [200, {}, [Marshal.dump(env['omniauth.auth'].to_hash)]] }
    end.to_app
  end

  def request(method, path, params = {}, **options)
    env = Rack::MockRequest.env_for(path, method: method, params: params)
    env['rack.session'] = {}
    status, headers, body = app(**options).call(env)
    [status, headers, body.each.to_a.join]
  end

  def callback(wls_response, **options)
    params = wls_response.nil? ? {} : { 'WLS-Response' => wls_response }
    request('GET', '/auth/ucam-raven/callback', params, **options)
  end

  def auth_hash(body)
    Marshal.load(body)
  end

  # Builds a WLS-Response in the format described by the WAA->WLS protocol,
  # version 3. Any field can be overridden, and the signature is computed over
  # the first 12 fields as a real WLS would.
  def wls_response(issue: Time.now.utc, key: RavenTestHelper.wls_key, tamper: false, **fields)
    values = {
      ver: '3', status: '200', msg: '', issue: issue.strftime('%Y%m%dT%H%M%SZ'), id: '1544712000-25821-12',
      url: CALLBACK_URL, principal: 'abc123', ptags: 'current', auth: 'pwd', sso: '', life: '36000',
      params: '', kid: KEY_ID
    }.merge(fields)
    parts = values.values
    signature = key.sign(OpenSSL::Digest::SHA1.new, parts.first(12).join('!'))
    signature = signature.reverse if tamper
    (parts + [[signature].pack('m0').tr('+/=', '-._')]).join('!')
  end
end
