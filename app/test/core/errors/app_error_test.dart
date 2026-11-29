import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('maps every server error code', () {
    const cases = {
      'not_authorized': AppErrorCode.notAuthorized,
      'firm_read_only': AppErrorCode.firmReadOnly,
      'core_seat_limit_reached': AppErrorCode.coreSeatLimitReached,
      'last_admin': AppErrorCode.lastAdmin,
      'invalid_gstin': AppErrorCode.invalidGstin,
      'invalid_phone': AppErrorCode.invalidPhone,
      'invalid_input': AppErrorCode.invalidInput,
      'project_limit_reached': AppErrorCode.projectLimitReached,
      'dependency_cycle': AppErrorCode.dependencyCycle,
      'open_snags': AppErrorCode.openSnags,
      'invalid_dates': AppErrorCode.invalidDates,
      'insufficient_stock': AppErrorCode.insufficientStock,
      'invalid_state': AppErrorCode.invalidState,
    };
    cases.forEach((message, code) {
      expect(appErrorFrom(PostgrestException(message: message)), code, reason: message);
    });
  });

  test('network failures map to network', () {
    expect(appErrorFrom(const SocketException('offline')), AppErrorCode.network);
  });

  test('anything else is unknown', () {
    expect(appErrorFrom(Exception('x')), AppErrorCode.unknown);
    expect(appErrorFrom(PostgrestException(message: 'something new')), AppErrorCode.unknown);
  });
}
