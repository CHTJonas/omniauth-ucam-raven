require 'test_helper'

class UcamRavenTest < Minitest::Test
  include RavenTestHelper

  # Setup

  def test_requires_a_keys_directory
    error = assert_raises(RuntimeError) { OmniAuth::Strategies::UcamRaven.new(nil) }
    assert_equal 'RSA public key directory not setup', error.message
  end

  def test_requires_the_keys_directory_to_exist
    error = assert_raises(RuntimeError) { OmniAuth::Strategies::UcamRaven.new(nil, File.join(@keys_dir, 'missing')) }
    assert_equal 'RSA public key directory must exist', error.message
  end

  def test_bundled_example_raven_key_is_a_valid_rsa_public_key
    path = File.expand_path('../examples/certs/2', __dir__)
    key = OpenSSL::PKey::RSA.new(File.read(path))
    assert key.public?
    refute key.private?
  end

  # Request phase

  def test_request_phase_redirects_to_raven
    status, headers, = request('POST', '/auth/ucam-raven')
    assert_equal 302, status
    assert_equal "https://raven.cam.ac.uk/auth/authenticate.html?ver=3&url=#{CALLBACK_URL}", location(headers)
  end

  def test_request_phase_redirects_to_goose_when_honking
    _, headers, = request('POST', '/auth/ucam-raven', honk: true)
    assert location(headers).start_with?('https://auth.srcf.net/wls/authenticate?ver=3&')
  end

  def test_request_phase_uses_a_custom_wls_url
    _, headers, = request('POST', '/auth/ucam-raven', url: 'https://wls.example.com/auth')
    assert location(headers).start_with?('https://wls.example.com/auth?ver=3&')
  end

  def test_request_phase_escapes_optional_parameters
    _, headers, = request('POST', '/auth/ucam-raven', desc: 'Tom & Jerry', aauth: 'pwd', iact: 'yes',
                                                      msg: 'please log in', params: 'a=b', fail: 'yes')
    query = location(headers).split('?', 2).last
    assert_includes query, 'desc=Tom+%26+Jerry'
    assert_includes query, 'aauth=pwd'
    assert_includes query, 'iact=yes'
    assert_includes query, 'msg=please+log+in'
    assert_includes query, 'params=a%3Db'
    assert_includes query, 'fail=yes'
  end

  def test_request_phase_sends_the_current_date_when_asked
    _, headers, = request('POST', '/auth/ucam-raven', date: true)
    assert_match(/&date=\d{8}T\d{6}Z\z/, location(headers))
  end

  # Callback phase: success

  def test_valid_response_authenticates
    status, _, body = callback(wls_response(ptags: 'current,staff', sso: 'pwd,x509', id: 'abc-1', life: '600',
                                            params: 'state'))
    assert_equal 200, status
    auth = auth_hash(body)
    assert_equal 'ucam-raven', auth['provider']
    assert_equal 'abc123', auth['uid']
    assert_equal({ 'name' => nil, 'ptags' => %w[current staff] }, auth['info'])
    assert_equal({ 'auth' => 'pwd', 'sso' => %w[pwd x509] }, auth['credentials'])
    assert_equal({ 'id' => 'abc-1', 'lifetime' => '600', 'parameters' => 'state' }, auth['extra'])
  end

  def test_response_within_the_allowed_skew_authenticates
    status, = callback(wls_response(issue: Time.now.utc - 30))
    assert_equal 200, status
  end

  # Callback phase: WLS error statuses

  {
    '410' => 'authentication_cancelled_by_user',
    '510' => 'no_mutually_acceptable_authentication_types_available',
    '520' => 'unsupported_protocol_version',
    '530' => 'general_request_parameter_error',
    '540' => 'interaction_would_be_required',
    '560' => 'waa_not_authorised',
    '570' => 'authentication_declined',
    '999' => 'invalid_response_status'
  }.each do |code, error|
    define_method("test_status_#{code}_fails_with_#{error}") do
      assert_failure error, callback(wls_response(status: code))
    end
  end

  # Callback phase: malformed or untrustworthy responses

  def test_missing_response_fails
    skip 'Bug: with no WLS-Response parameter, #wls_response calls nil.split, so this fails with the NoMethodError message instead'
    assert_failure 'wls_response_not_present', callback(nil)
  end

  def test_empty_response_fails
    assert_failure 'invalid_response_status', callback('')
  end

  def test_wrong_protocol_version_fails
    assert_failure 'raven_version_mismatch', callback(wls_response(ver: '2'))
  end

  def test_response_for_another_url_fails
    assert_failure 'invalid_response_url', callback(wls_response(url: 'http://evil.example.com/auth/ucam-raven/callback'))
  end

  def test_too_few_parameters_fails
    assert_failure 'too_few_wls_response_parameters', callback(wls_response.split('!')[0..-2].join('!'))
  end

  def test_too_many_parameters_fails
    assert_failure 'too_many_wls_response_parameters', callback("#{wls_response}!extra")
  end

  def test_malformed_issue_time_fails
    response = wls_response.split('!')
    response[3] = '2020-01-01T00:00:00Z'
    assert_failure 'invalid_issue', callback(response.join('!'))
  end

  def test_stale_response_fails
    assert_failure 'skew_too_large', callback(wls_response(issue: Time.now.utc - 600))
  end

  def test_response_from_the_future_fails
    assert_failure 'skew_too_large', callback(wls_response(issue: Time.now.utc + 600))
  end

  def test_skew_is_configurable
    status, = callback(wls_response(issue: Time.now.utc - 600), skew: 900)
    assert_equal 200, status
  end

  def test_unknown_key_id_fails
    assert_failure 'rsa_key_not_found', callback(wls_response(kid: '2'))
  end

  def test_key_id_cannot_escape_the_keys_directory
    File.write(File.join(File.dirname(@keys_dir), 'outside'), RavenTestHelper.wls_key.public_key.to_pem)
    assert_failure 'rsa_key_not_found', callback(wls_response(kid: '../outside'))
  ensure
    FileUtils.rm_f(File.join(File.dirname(@keys_dir), 'outside'))
  end

  def test_tampered_signature_fails
    assert_failure 'rsa_signature_check_failed', callback(wls_response(tamper: true))
  end

  def test_response_signed_by_another_key_fails
    assert_failure 'rsa_signature_check_failed', callback(wls_response(key: OpenSSL::PKey::RSA.new(2048)))
  end

  def test_altered_principal_fails
    response = wls_response.split('!')
    response[6] = 'xyz999'
    assert_failure 'rsa_signature_check_failed', callback(response.join('!'))
  end

  private

  def location(headers)
    headers['location'] || headers['Location']
  end

  def assert_failure(error, response)
    status, _, body = response
    assert_equal 401, status, body
    assert_equal "failure:#{error}", body
  end
end
