/*
 * Copyright (c) 2023 European Commission
 *
 * Licensed under the EUPL, Version 1.2 or - as soon they will be approved by the European
 * Commission - subsequent versions of the EUPL (the "Licence"); You may not use this work
 * except in compliance with the Licence.
 *
 * You may obtain a copy of the Licence at:
 * https://joinup.ec.europa.eu/software/page/eupl
 *
 * Unless required by applicable law or agreed to in writing, software distributed under
 * the Licence is distributed on an "AS IS" basis, WITHOUT WARRANTIES OR CONDITIONS OF
 * ANY KIND, either express or implied. See the Licence for the specific language
 * governing permissions and limitations under the Licence.
 */

public struct AnalyticsConstants {

  public struct TraceName {
    public static let issuance = "Issuance"
    public static let presentation = "Presentation"
    public static let error = "Error"
  }

  public struct TraceAttribute {
    public static let status = "status"
    public static let errorCode = "error_code"
    public static let serverTraceID = "server_trace_id"
    public static let errorClass = "error_class"
    public static let errorOrigin = "error_origin"
    public static let errorDiagnosticCase = "error_diagnostic_case"
  }

  public struct TraceStatus {
    public static let success = "success"
    public static let failure = "fails"
    public static let declined = "declined"
  }
}
