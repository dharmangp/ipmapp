// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'IPMAPP';

  @override
  String get errorNotAuthorized => 'You don\'t have permission to do that.';

  @override
  String get errorFirmReadOnly =>
      'This workspace is read-only. Renew your plan to make changes.';

  @override
  String get errorCoreSeatLimitReached =>
      'Your plan\'s core-user limit is reached. Add a seat or upgrade.';

  @override
  String get errorLastAdmin => 'A firm needs at least one admin.';

  @override
  String get errorInvalidGstin =>
      'That GSTIN is not valid. Check the 15 characters.';

  @override
  String get errorInvalidPhone => 'Enter a 10-digit Indian mobile number.';

  @override
  String get errorInvalidInput => 'Some details are missing or not valid.';

  @override
  String get errorNetwork =>
      'No connection. Check your internet and try again.';

  @override
  String get errorUnknown => 'Something went wrong. Please try again.';

  @override
  String get errorProjectLimitReached =>
      'Your plan\'s active-project limit is reached. Finish or archive a project, or upgrade.';

  @override
  String get errorDependencyCycle =>
      'That would make activities wait on each other in a loop.';

  @override
  String get errorOpenSnags =>
      'Close every open snag before finishing Snag Rectification.';

  @override
  String get errorInvalidDates =>
      'Check the dates: the end can\'t be before the start.';

  @override
  String get errorInsufficientStock => 'Not enough stock there for that.';

  @override
  String errorInsufficientStockAt(String location) {
    return 'Not enough stock at $location for that.';
  }

  @override
  String get errorInvalidState =>
      'This request has moved on. Refresh and try again.';

  @override
  String get errorFileTooLarge => 'Files must be 20 MB or smaller.';

  @override
  String get errorRequired => 'Required';

  @override
  String get errorInvalidEmail => 'Enter a valid email address.';

  @override
  String get errorNameLength => 'Use 2 to 120 characters.';

  @override
  String get errorPasswordShort => 'Use at least 8 characters.';

  @override
  String get errorPasswordMismatch => 'Passwords don\'t match.';

  @override
  String get signInTitle => 'Sign in';

  @override
  String get signUpTitle => 'Create your firm\'s account';

  @override
  String get signUpTrialNote => '14-day free trial. No card needed.';

  @override
  String get tabEmail => 'Email';

  @override
  String get tabMobileOtp => 'Mobile OTP';

  @override
  String get orDivider => 'or';

  @override
  String get fieldEmail => 'Email';

  @override
  String get fieldPassword => 'Password';

  @override
  String get fieldConfirmPassword => 'Confirm password';

  @override
  String get fieldFullName => 'Your name';

  @override
  String get fieldFirmName => 'Firm name';

  @override
  String get fieldMobile => 'Mobile number';

  @override
  String get fieldGstinOptional => 'GSTIN (optional)';

  @override
  String get actionSignIn => 'Sign in';

  @override
  String get actionSendCode => 'Send code';

  @override
  String get actionVerify => 'Verify';

  @override
  String get actionResendCode => 'Resend code';

  @override
  String get actionContinueWithGoogle => 'Continue with Google';

  @override
  String get actionCreateAccount => 'Create an account';

  @override
  String get actionForgotPassword => 'Forgot password?';

  @override
  String get actionHaveAccount => 'Already have an account? Sign in';

  @override
  String get actionCreateFirmAndTrial => 'Create firm & start free trial';

  @override
  String get actionBackToSignIn => 'Back to sign in';

  @override
  String get actionSendResetLink => 'Send reset link';

  @override
  String get otpTitle => 'Enter the code';

  @override
  String otpSentTo(String phone) {
    return 'We sent a 6-digit code to $phone.';
  }

  @override
  String otpResendIn(int seconds) {
    return 'Resend code in ${seconds}s';
  }

  @override
  String get checkEmailTitle => 'Check your email';

  @override
  String get checkEmailBody =>
      'We sent a confirmation link to your email. Open it, then sign in.';

  @override
  String get forgotPasswordTitle => 'Reset your password';

  @override
  String get forgotPasswordBody =>
      'Enter your email and we\'ll send a reset link.';

  @override
  String get resetLinkSent =>
      'If an account exists for that email, a reset link is on its way.';

  @override
  String bannerTrialDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Trial: $days days left',
      one: 'Trial: 1 day left',
      zero: 'Trial: ends today',
    );
    return '$_temp0';
  }

  @override
  String bannerFreeRolesOnly(String date) {
    return 'Read-only: renew your plan. Site staff can keep working until $date.';
  }

  @override
  String get bannerReadOnly => 'Read-only: renew your plan to continue.';

  @override
  String get bannerSuspended => 'Account suspended: contact support.';

  @override
  String get navHome => 'Home';

  @override
  String get navTeam => 'Team';

  @override
  String get navProjects => 'Projects';

  @override
  String get projectsNew => 'New project';

  @override
  String get projectsCreate => 'Create project';

  @override
  String get projectsEmpty => 'No projects here yet.';

  @override
  String get projectsFilterActive => 'Active';

  @override
  String projectTarget(String date) {
    return 'Target $date';
  }

  @override
  String projectOpenSnags(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open snags',
      one: '1 open snag',
    );
    return '$_temp0';
  }

  @override
  String projectOpenIssues(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open issues',
      one: '1 open issue',
    );
    return '$_temp0';
  }

  @override
  String get projectName => 'Project name';

  @override
  String get projectClientName => 'Client name';

  @override
  String get projectClientMobile => 'Client mobile';

  @override
  String get projectClientEmail => 'Client email';

  @override
  String get projectSiteAddress => 'Site address';

  @override
  String get projectLocationNotSet => 'Site location not set';

  @override
  String projectLocationSet(String lat, String lng) {
    return 'Location set ✓ $lat, $lng';
  }

  @override
  String get projectUseMyLocation => 'Use my current location';

  @override
  String get locationUnavailable =>
      'Couldn\'t get your location. Check location permission and try again.';

  @override
  String get projectGeofence => 'Attendance radius (metres)';

  @override
  String get projectGeofenceRange => 'Use 20 to 1000 metres.';

  @override
  String get projectType => 'Project type';

  @override
  String get projectArea => 'Area (sq ft)';

  @override
  String get projectBudget => 'Budget';

  @override
  String get projectStartDate => 'Start date';

  @override
  String get projectTargetDate => 'Target date';

  @override
  String get projectTemplate => 'Template';

  @override
  String get projectTypeResidential => 'Residential';

  @override
  String get projectTypeCommercial => 'Commercial';

  @override
  String get projectTypeOffice => 'Office';

  @override
  String get projectTypeRetail => 'Retail';

  @override
  String get projectTypeHospitality => 'Hospitality';

  @override
  String get projectStatusPlanning => 'Planning';

  @override
  String get projectStatusActive => 'Active';

  @override
  String get projectStatusOnHold => 'On hold';

  @override
  String get projectStatusCompleted => 'Completed';

  @override
  String get projectStatusArchived => 'Archived';

  @override
  String get healthGreen => 'On track';

  @override
  String get healthAmber => 'Needs attention';

  @override
  String get healthRed => 'At risk';

  @override
  String get activityNotStarted => 'Not started';

  @override
  String get activityInProgress => 'In progress';

  @override
  String get activityOnHold => 'On hold';

  @override
  String get activityDone => 'Done';

  @override
  String get activitySkipped => 'Skipped';

  @override
  String get templatesTitle => 'Templates';

  @override
  String get activityOverdue => 'Overdue';

  @override
  String phaseLabel(int n) {
    return 'Phase $n';
  }

  @override
  String get openSnagList => 'Open snag list';

  @override
  String progressPercent(int pct) {
    return 'Progress $pct%';
  }

  @override
  String get progressNote => 'Note (optional)';

  @override
  String get progressAddPhotos => 'Add photos';

  @override
  String progressPhotosChosen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String get progressLog => 'Progress log';

  @override
  String projectStarts(String date) {
    return 'Starts $date';
  }

  @override
  String activitiesMoved(int count) {
    return 'Moved $count activities to keep the order.';
  }

  @override
  String activityEditTitle(String code) {
    return 'Edit activity $code';
  }

  @override
  String get activityName => 'Activity name';

  @override
  String get activityRooms => 'Rooms';

  @override
  String get activityRoomsHint =>
      'Separate rooms with commas, e.g. Kitchen, Master Bedroom';

  @override
  String get activityOwner => 'Owner';

  @override
  String get activityNoOwner => 'No owner';

  @override
  String get activityNotes => 'Notes';

  @override
  String get activityOptional => 'Optional (can be skipped)';

  @override
  String get activityStart => 'Planned start';

  @override
  String get activityEnd => 'Planned end';

  @override
  String get activityDays => 'Days';

  @override
  String get activityDependsOn => 'Waits for';

  @override
  String get activitySubtaskName => 'New sub-task';

  @override
  String get activityAddSubtask => 'Add sub-task';

  @override
  String get activityMoveUp => 'Move up';

  @override
  String get activityMoveDown => 'Move down';

  @override
  String activityDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String get activityDeleteBody =>
      'Its sub-tasks and progress log are deleted too.';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionAdd => 'Add';

  @override
  String get planEditMode => 'Edit plan';

  @override
  String get planViewChecklist => 'Checklist';

  @override
  String get planViewTimeline => 'Timeline';

  @override
  String get ganttZoom => 'Zoom';

  @override
  String get planAddActivity => 'Add activity';

  @override
  String get planAddPhase => 'Add phase';

  @override
  String get planPhase => 'Phase';

  @override
  String get planSaveTemplate => 'Save as template';

  @override
  String get templateName => 'Template name';

  @override
  String get templatesBody =>
      'New projects copy the default template. Save a project as a template from its Plan tab.';

  @override
  String get templateDefault => 'Default for new projects';

  @override
  String get templateMakeDefault => 'Make default';

  @override
  String get templateKeepOne => 'Keep at least one template.';

  @override
  String get snagAdd => 'Add snag';

  @override
  String get snagTitle => 'What needs fixing';

  @override
  String get snagRoom => 'Room';

  @override
  String get snagDue => 'Fix by';

  @override
  String snagDueOn(String date) {
    return 'Fix by $date';
  }

  @override
  String snagsOpenBanner(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open snags: Snag Rectification can\'t be finished yet.',
      one: '1 open snag: Snag Rectification can\'t be finished yet.',
    );
    return '$_temp0';
  }

  @override
  String get snagsEmpty => 'No snags. Add them during the client walkthrough.';

  @override
  String get snagNoWalkthrough =>
      'This project has no client walkthrough activity, so snags can\'t be added.';

  @override
  String get issueAdd => 'Raise issue';

  @override
  String get issueTitle => 'Title';

  @override
  String get issueDescription => 'Details';

  @override
  String get issueActivity => 'Linked activity';

  @override
  String get issueNoActivity => 'None';

  @override
  String get issueOpen => 'Open';

  @override
  String get issueClosed => 'Closed';

  @override
  String get issuesEmpty => 'Nothing here.';

  @override
  String get variationAdd => 'Add variation';

  @override
  String get variationAmount => 'Amount';

  @override
  String get variationReduction => 'This reduces the contract (credit)';

  @override
  String get variationDraft => 'Draft';

  @override
  String get variationApproved => 'Approved';

  @override
  String get variationRejected => 'Rejected';

  @override
  String get variationApprove => 'Approve';

  @override
  String get variationReject => 'Reject';

  @override
  String variationsApprovedTotal(String amount) {
    return 'Approved total $amount';
  }

  @override
  String get variationsEmpty => 'No variations yet.';

  @override
  String get galleryEmpty =>
      'No photos yet. Photos added with progress updates, snags and issues appear here.';

  @override
  String get filesUpload => 'Upload file';

  @override
  String get filesEmpty =>
      'No files yet. Upload drawings, quotations and other documents.';

  @override
  String get commentsEmpty => 'No comments yet.';

  @override
  String get commentsHint => 'Write a comment';

  @override
  String get commentsSend => 'Send';

  @override
  String get commentsFormerMember => 'Former member';

  @override
  String get projectTeamTitle => 'On this project';

  @override
  String get projectTeamAdd => 'Add from your team';

  @override
  String get projectTeamRemove => 'Remove from project';

  @override
  String get settingsStatus => 'Project status';

  @override
  String get settingsDetails => 'Project details';

  @override
  String settingsStatusConfirm(String status) {
    return 'Mark as $status?';
  }

  @override
  String get settingsArchiveBody =>
      'Archived projects are hidden from the active list and free a project slot. You can reactivate it later if a slot is free.';

  @override
  String get settingsCompleteBody =>
      'Completed projects free a project slot and stay visible under Completed.';

  @override
  String get tabPlan => 'Plan';

  @override
  String get tabSnags => 'Snags';

  @override
  String get tabIssues => 'Issues';

  @override
  String get tabVariations => 'Variations';

  @override
  String get tabGallery => 'Gallery';

  @override
  String get tabFiles => 'Files';

  @override
  String get tabComments => 'Comments';

  @override
  String get tabTeam => 'Team';

  @override
  String get tabSettings => 'Settings';

  @override
  String get homeProjectsTileBody => 'Plans, progress and snags.';

  @override
  String get navOwnerConsole => 'Owner console';

  @override
  String get actionSignOut => 'Sign out';

  @override
  String get actionRetry => 'Retry';

  @override
  String get splashLoadError =>
      'Couldn\'t load your workspace. Check your connection.';

  @override
  String get createFirmTitle => 'Set up your firm';

  @override
  String get createFirmBody => 'Create your firm to start a 14-day free trial.';

  @override
  String get actionCreateFirm => 'Create firm';

  @override
  String get selectFirmTitle => 'Choose a firm';

  @override
  String get selectFirmBody =>
      'You belong to more than one firm. Pick one to work in.';

  @override
  String get switchFirm => 'Switch firm';

  @override
  String homeWelcome(String firm) {
    return 'Welcome to $firm';
  }

  @override
  String get homeTeamTileBody => 'Invite people and set their roles.';

  @override
  String get homeOwnerTileBody => 'All firms, plans and trials.';

  @override
  String get roleAdmin => 'Admin';

  @override
  String get roleProjectManager => 'Project manager';

  @override
  String get roleDesigner => 'Designer';

  @override
  String get rolePurchaseManager => 'Purchase manager';

  @override
  String get roleSiteEngineer => 'Site engineer';

  @override
  String get roleAccountant => 'Accountant';

  @override
  String get roleRider => 'Rider';

  @override
  String get roleLabour => 'Labour';

  @override
  String get roleContractor => 'Contractor';

  @override
  String get roleClient => 'Client';

  @override
  String teamCoreSeats(int used, int limit) {
    return 'Core users $used / $limit';
  }

  @override
  String teamCoreSeatsUnlimited(int used) {
    return 'Core users $used / unlimited';
  }

  @override
  String get membersSection => 'Members';

  @override
  String get invitePendingSection => 'Waiting to join';

  @override
  String get actionInvite => 'Invite';

  @override
  String get inviteTitle => 'Invite someone';

  @override
  String get inviteContactHint =>
      'Add an email, a mobile number, or both. They join when they sign in with it.';

  @override
  String get inviteSeatHint => 'Uses one paid seat.';

  @override
  String get inviteSent =>
      'Invitation saved. They join when they sign in with that email or number.';

  @override
  String get rolesPaidSeats => 'Paid seats';

  @override
  String get rolesFree => 'Free';

  @override
  String get actionSave => 'Save';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionRemove => 'Remove from firm';

  @override
  String get actionCancelInvite => 'Cancel invite';

  @override
  String confirmRemoveTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String get confirmRemoveBody =>
      'They lose access to this firm straight away.';

  @override
  String get rolePermissionsTitle => 'Role permissions';

  @override
  String get rolePermissionsBody => 'Admins always have every permission.';

  @override
  String get statusTrial => 'Trial';

  @override
  String get statusActive => 'Active';

  @override
  String get statusPastDue => 'Past due';

  @override
  String get statusSuspended => 'Suspended';

  @override
  String get statusFreeForever => 'Free forever';

  @override
  String get ownerSearch => 'Search firms or owner email';

  @override
  String get ownerFilterAll => 'All';

  @override
  String get ownerColFirm => 'Firm';

  @override
  String get ownerColStatus => 'Status';

  @override
  String get ownerColPlan => 'Plan';

  @override
  String get ownerColCoreUsers => 'Core users';

  @override
  String get ownerColMembers => 'Members';

  @override
  String get ownerColProjects => 'Projects';

  @override
  String ownerProjectsShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count projects',
      one: '1 project',
    );
    return '$_temp0';
  }

  @override
  String projectsSeats(int used, int limit) {
    return 'Projects $used / $limit';
  }

  @override
  String projectsSeatsUnlimited(int used) {
    return 'Projects $used / unlimited';
  }

  @override
  String get ownerColStorage => 'Storage (MB)';

  @override
  String get ownerColOwner => 'Owner';

  @override
  String get ownerColCreated => 'Created';

  @override
  String get ownerColTrialEnds => 'Trial ends';

  @override
  String ownerCoreUsersShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count core users',
      one: '1 core user',
    );
    return '$_temp0';
  }

  @override
  String ownerTrialEnds(String date) {
    return 'Trial ends $date';
  }

  @override
  String get ownerExtendTrial => 'Extend trial';

  @override
  String ownerDays(int days) {
    return '$days days';
  }

  @override
  String get ownerSetStatus => 'Set status';

  @override
  String ownerConfirmStatusTitle(String status) {
    return 'Change status to $status?';
  }

  @override
  String get ownerConfirmStatusBody =>
      'This changes what the firm can do straight away.';

  @override
  String get ownerChangePlan => 'Plan and extras';

  @override
  String get ownerExtraUsers => 'Extra core users';

  @override
  String get ownerExtraProjects => 'Extra projects';

  @override
  String get ownerExport => 'Export data';

  @override
  String get ownerExportBody =>
      'Download everything this firm has stored, as a JSON file.';

  @override
  String get ownerExported => 'Export saved.';

  @override
  String get ownerSaved => 'Saved.';

  @override
  String get platformSettingsTitle => 'Seller details';

  @override
  String get platformSettingsBody =>
      'Printed on subscription GST invoices. The state decides CGST/SGST or IGST.';

  @override
  String get settingsLegalName => 'Legal name';

  @override
  String get settingsGstin => 'GSTIN';

  @override
  String get settingsStateCode => 'State code (2 digits)';

  @override
  String get importTitle => 'Import from Excel';

  @override
  String get importBadFile => 'This file isn\'t an Excel (.xlsx) workbook.';

  @override
  String get importSheet => 'Sheet';

  @override
  String get importHeaderRow => 'Header row';

  @override
  String importRowN(int n) {
    return 'Row $n';
  }

  @override
  String get importNotUsed => '— not used —';

  @override
  String get importRequiredHint => '* required';

  @override
  String get importPreview => 'Preview';

  @override
  String get importNoRows => 'No rows to import yet. Match the columns above.';

  @override
  String importRowsButton(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Import $count rows',
      one: 'Import 1 row',
    );
    return '$_temp0';
  }

  @override
  String importDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Imported $count rows.',
      one: 'Imported 1 row.',
      zero: 'Nothing new imported.',
    );
    return '$_temp0';
  }

  @override
  String get itemName => 'Name';

  @override
  String get itemUnit => 'Unit';

  @override
  String get itemCode => 'Code';

  @override
  String get itemBrand => 'Brand';

  @override
  String get itemSize => 'Size';

  @override
  String get itemColour => 'Colour';

  @override
  String get itemCategory => 'Category';

  @override
  String get itemRate => 'Rate (₹)';

  @override
  String get catalogueSearchHint => 'Search name, code, brand, size…';

  @override
  String get catalogueAdd => 'Add item';

  @override
  String get catalogueMerge => 'Merge duplicates';

  @override
  String get catalogueMergeHelp =>
      'Pick the item to keep, then tick its duplicates. Their requests, stock and minimums move to the kept item.';

  @override
  String get catalogueMergeKeep => 'Keep';

  @override
  String get catalogueMergeTake => 'Merge';

  @override
  String get catalogueMergeConfirm => 'Merge';

  @override
  String get catalogueEmpty => 'No items yet. Add one or import a spreadsheet.';

  @override
  String get catalogueItemNew => 'New item';

  @override
  String get catalogueItemEdit => 'Edit item';

  @override
  String get urgencyJet => 'Jet (1 hour)';

  @override
  String get urgencyTurbo => 'Turbo (4 hours)';

  @override
  String get urgencyNormal => 'Normal (about a day)';

  @override
  String get requestStatusDraft => 'Draft';

  @override
  String get requestStatusPendingApproval => 'Pending Approval';

  @override
  String get requestStatusApproved => 'Approved';

  @override
  String get requestStatusWaitingDelivery => 'Waiting Delivery';

  @override
  String get requestStatusPickedUp => 'Picked Up';

  @override
  String get requestStatusDeliveredBillPending => 'Delivered – Bill Pending';

  @override
  String get requestStatusDeliveredBillUploaded => 'Delivered – Bill Uploaded';

  @override
  String get requestStatusVerified => 'Verified';

  @override
  String get requestStatusRejected => 'Rejected';

  @override
  String get requestStatusCancelled => 'Cancelled';

  @override
  String get billGst => 'GST bill';

  @override
  String get billNonGst => 'Non-GST bill';

  @override
  String get billNone => 'No bill';

  @override
  String get paymentAdvance => 'Advance';

  @override
  String get paymentCredit => 'Credit';

  @override
  String get moveDelivery => 'Delivery';

  @override
  String get moveTransferOut => 'Transfer out';

  @override
  String get moveTransferIn => 'Transfer in';

  @override
  String get moveAdjustment => 'Correction';

  @override
  String get moveDisposal => 'Disposal';

  @override
  String get moveReturnIn => 'Returned from job work';

  @override
  String get transferRequested => 'Requested';

  @override
  String get transferPickedUp => 'In transit';

  @override
  String get transferReceived => 'Received';

  @override
  String get transferCancelled => 'Cancelled';

  @override
  String get requestNewTitle => 'New material request';

  @override
  String get requestEditTitle => 'Edit request';

  @override
  String get requestLocation => 'For (site or store)';

  @override
  String get requestUrgency => 'Urgency';

  @override
  String get requestItems => 'Items';

  @override
  String get requestAddItem => 'Add an item from the catalogue';

  @override
  String get requestQty => 'Quantity';

  @override
  String get requestQtyInvalid => 'Above 0, up to 3 decimals';

  @override
  String get requestRate => 'Rate';

  @override
  String get requestRemarks => 'Remarks';

  @override
  String get requestWhatIsNeeded =>
      'What\'s needed (for example 10 bags of putty)';

  @override
  String get requestAddPhotoRequired => 'Add a photo *';

  @override
  String get requestSaveDraft => 'Save draft';

  @override
  String get requestSubmit => 'Submit for approval';

  @override
  String requestRecentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ordered $count times here in the last 14 days',
      one: 'Ordered once here in the last 14 days',
    );
    return '$_temp0';
  }

  @override
  String requestRecentLast(String rate, String unit) {
    return 'last $rate/$unit';
  }

  @override
  String requestRecentFrom(String vendor) {
    return 'from $vendor';
  }

  @override
  String get progressOrderMaterial => 'Order material';

  @override
  String get navMaterials => 'Materials';

  @override
  String get actionOpen => 'Open';

  @override
  String get actionBack => 'Back';

  @override
  String get materialsTabRequests => 'Requests';

  @override
  String get materialsTabApprovals => 'Approvals';

  @override
  String get materialsTabCatalogue => 'Catalogue';

  @override
  String get requestNewShort => 'New request';

  @override
  String get requestTitle => 'Material request';

  @override
  String get requestFilterAll => 'All';

  @override
  String get requestFilterMine => 'Mine';

  @override
  String get requestFilterToApprove => 'To approve';

  @override
  String get requestFilterToBuy => 'To buy';

  @override
  String get requestFilterDeliveries => 'My deliveries';

  @override
  String get requestListEmpty => 'No requests here.';

  @override
  String requestLineCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'no items',
    );
    return '$_temp0';
  }

  @override
  String requestWaitingDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Waiting $days days',
      one: 'Waiting 1 day',
    );
    return '$_temp0';
  }

  @override
  String get requestEdit => 'Edit';

  @override
  String get requestApprove => 'Approve';

  @override
  String get requestReject => 'Reject';

  @override
  String get requestAssign => 'Assign rider and vendors';

  @override
  String get requestPickedUp => 'Picked up';

  @override
  String get requestDeliver => 'Record delivery';

  @override
  String get requestBill => 'Record bill';

  @override
  String get requestVerify => 'Verify';

  @override
  String get requestCancel => 'Cancel request';

  @override
  String requestCancelTitle(String number) {
    return 'Cancel $number?';
  }

  @override
  String get requestRejectTitle => 'Reject request';

  @override
  String get requestRejectReason => 'Reason';

  @override
  String get requestPhotoKind => 'Photo request';

  @override
  String requestRaisedBy(String name) {
    return 'Raised by $name';
  }

  @override
  String requestRider(String name) {
    return 'Rider: $name';
  }

  @override
  String requestBalanceOf(String number) {
    return 'Balance of $number';
  }

  @override
  String requestRejectedBecause(String reason) {
    return 'Rejected: $reason';
  }

  @override
  String get requestRateWrong => 'Rate marked wrong';

  @override
  String get requestRateOk => 'Rate OK';

  @override
  String get requestRateWrongShort => 'Wrong';

  @override
  String requestVendor(String name) {
    return 'Vendor: $name';
  }

  @override
  String get requestUnavailable => 'Not available';

  @override
  String get requestUnavailableShort => 'Unavailable';

  @override
  String requestDelivered(String qty) {
    return 'Delivered: $qty';
  }

  @override
  String requestOrdered(String qty) {
    return 'Ordered $qty';
  }

  @override
  String get requestArrived => 'Arrived';

  @override
  String get requestNoLines =>
      'No items yet. An approver adds them from the photo.';

  @override
  String get requestFiles => 'Photos and bills';

  @override
  String get requestFilePhoto => 'Photo';

  @override
  String get requestFileDelivery => 'Delivery photo';

  @override
  String get requestFileBill => 'Bill';

  @override
  String requestApproveTitle(String number) {
    return 'Approve $number';
  }

  @override
  String get requestApproveHelp =>
      'Mark any rate that looks wrong. The purchase manager sees the mark.';

  @override
  String get requestRiderLabel => 'Rider';

  @override
  String requestVendorFor(String item) {
    return 'Vendor for $item';
  }

  @override
  String get requestNoVendor => 'No vendor yet';

  @override
  String get vendorNew => 'New vendor';

  @override
  String get vendorName => 'Name';

  @override
  String get requestDeliverHelp =>
      'Enter what arrived. Anything short or unavailable becomes a new draft for the balance.';

  @override
  String get requestDeliveryPhoto => 'Delivery photo *';

  @override
  String get requestBillPhoto => 'Bill photo *';

  @override
  String requestBalanceSaved(int count, String number) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Balance of $count lines saved as a new draft $number',
      one: 'Balance of 1 line saved as a new draft $number',
    );
    return '$_temp0';
  }

  @override
  String get materialsTabStock => 'Stock';

  @override
  String get stockLocation => 'Site or store';

  @override
  String get stockNoLocations => 'No sites or stores to show yet.';

  @override
  String get stockEmpty => 'Nothing in stock here yet.';

  @override
  String get stockLow => 'Low';

  @override
  String stockMinShort(String qty) {
    return 'min $qty';
  }

  @override
  String get stockWatch => 'Watch this item';

  @override
  String get stockAdjust => 'Adjust';

  @override
  String stockAdjustTitle(String item) {
    return 'Adjust $item';
  }

  @override
  String stockNow(String qty) {
    return 'Now: $qty';
  }

  @override
  String get stockAdjustHelp => 'Use a minus sign to reduce, for example -5';

  @override
  String get stockReason => 'Reason *';

  @override
  String get disposalDump => 'Dump';

  @override
  String get disposalScrap => 'Scrap dealer';

  @override
  String get disposalLandfill => 'Landfill';

  @override
  String get stockSetMinimum => 'Set minimum';

  @override
  String stockSetMinimumFor(String item) {
    return 'Minimum for $item';
  }

  @override
  String get stockMinimum => 'Minimum';

  @override
  String get stockMinimumHelp => 'Leave empty to remove the minimum';

  @override
  String get stockTransfer => 'Transfer';

  @override
  String get stockTransferTo => 'To';

  @override
  String get stockTransfers => 'Transfers';

  @override
  String get stockReceived => 'Received';

  @override
  String get stockSuggested => 'Most ordered (last 90 days)';

  @override
  String stockOrderCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count orders',
      one: '1 order',
    );
    return '$_temp0';
  }

  @override
  String stockTimelineTitle(String item) {
    return '$item: history';
  }

  @override
  String get ffeCatFurniture => 'Furniture';

  @override
  String get ffeCatFixture => 'Fixture';

  @override
  String get ffeCatFinish => 'Finish';

  @override
  String get ffeCatAppliance => 'Appliance';

  @override
  String get ffeCatSoftFurnishing => 'Soft furnishing';

  @override
  String get ffeCatLighting => 'Lighting';

  @override
  String get ffeCatSanitaryware => 'Sanitaryware';

  @override
  String get ffeSupplyInHouse => 'Made in-house';

  @override
  String get ffeSupplyBought => 'Bought';

  @override
  String get ffeSupplyClient => 'Client supplied';

  @override
  String get ffeStatusSpecified => 'Specified';

  @override
  String get ffeStatusAwaitingApproval => 'Awaiting Approval';

  @override
  String get ffeStatusApproved => 'Approved';

  @override
  String get ffeStatusOrdered => 'Ordered';

  @override
  String get ffeStatusDelivered => 'Delivered';

  @override
  String get ffeStatusInstalled => 'Installed';

  @override
  String get ffeColRoom => 'Room';

  @override
  String get ffeColItem => 'Item';

  @override
  String get ffeColCategory => 'Category';

  @override
  String get ffeColSize => 'Size';

  @override
  String get ffeColMaterial => 'Material';

  @override
  String get ffeColFinish => 'Finish';

  @override
  String get ffeColColour => 'Colour/Shade';

  @override
  String get ffeColBrand => 'Brand';

  @override
  String get ffeColModel => 'Model';

  @override
  String get ffeColQty => 'Qty';

  @override
  String get ffeColUnit => 'Unit';

  @override
  String get ffeColSupply => 'Supply';

  @override
  String get ffeColVendor => 'Vendor';

  @override
  String get ffeColBudgetRate => 'Budget rate';

  @override
  String get ffeColActualRate => 'Actual rate';

  @override
  String get ffeColStatus => 'Status';

  @override
  String get ffeColSpec => 'Specification';

  @override
  String get ffeColBudgetTotal => 'Budget';

  @override
  String ffePdfTitle(String project) {
    return '$project · FF&E schedule';
  }

  @override
  String ffePdfTitleRoom(String project, String room) {
    return '$project · FF&E schedule · $room';
  }

  @override
  String ffeBudgetShort(String amount) {
    return 'Budget $amount';
  }

  @override
  String ffeActualShort(String amount) {
    return 'Actual $amount';
  }

  @override
  String ffeBudgetTotal(String amount) {
    return 'Total budget $amount';
  }

  @override
  String ffeRoomSummary(int count, String budget) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0 · Budget $budget';
  }

  @override
  String get ffeAdd => 'Add item';

  @override
  String get ffeEdit => 'Edit item';

  @override
  String get ffeAddImage => 'Add reference image';

  @override
  String get ffeReplaceImage => 'Replace image';

  @override
  String get ffeLinkedActivities => 'Linked activities';

  @override
  String get ffeSelectToOrder => 'Select to order';

  @override
  String get ffeSelectHelp =>
      'Tick approved bought items to order them in one request.';

  @override
  String ffeOrderSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Order selected ($count)',
      zero: 'Order selected',
    );
    return '$_temp0';
  }

  @override
  String ffeOrdered(String number) {
    return 'Draft $number created';
  }

  @override
  String get ffeExportExcel => 'Export Excel';

  @override
  String get ffePdf => 'PDF';

  @override
  String get ffePdfWhole => 'Whole project';

  @override
  String ffePdfRoom(String room) {
    return 'Room: $room';
  }

  @override
  String get ffeSummaryTitle => 'Budget vs actual';

  @override
  String get ffeEmpty => 'No FF&E items yet. Add one or import a spreadsheet.';

  @override
  String get ffeNoMatch => 'Nothing matches these filters.';

  @override
  String ffeDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String ffeMarkAs(String status) {
    return 'Mark $status';
  }

  @override
  String get tabFfe => 'FF&E';

  @override
  String get materialsTabSuppliers => 'Stores & Vendors';

  @override
  String get projectSiteStock => 'Site stock';

  @override
  String get storesTitle => 'Stores';

  @override
  String get storeAdd => 'Add store';

  @override
  String get storeEdit => 'Edit store';

  @override
  String get storesEmpty => 'No stores yet.';

  @override
  String get storeName => 'Store name';

  @override
  String get storeAddress => 'Address';

  @override
  String get storeUseLocation => 'Use my location';

  @override
  String get storeRadiusLabel => 'Check-in radius';

  @override
  String storeRadius(int metres) {
    return '$metres m radius';
  }

  @override
  String get storeActive => 'In use';

  @override
  String get storeInactive => 'Not in use';

  @override
  String get vendorsTitle => 'Vendors';

  @override
  String get vendorsEmpty => 'No vendor balances.';

  @override
  String get vendorEdit => 'Edit vendor';

  @override
  String get vendorPhone => 'Phone';

  @override
  String get vendorGstin => 'GSTIN';

  @override
  String get homeMaterialsTileBody => 'Requests, stock and the catalogue';

  @override
  String homeApprovalsWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests waiting for approval',
      one: '1 request waiting for approval',
    );
    return '$_temp0';
  }

  @override
  String homeApprovalsOldest(int days) {
    return 'oldest $days days';
  }

  @override
  String get homeStockWatch => 'Stock watch';

  @override
  String get homeOpenStock => 'Open stock';

  @override
  String ffeRoomCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get stockAddItem => 'Add item';

  @override
  String get stockAddItemPick => 'Catalogue item';

  @override
  String get stockAddStock => 'Add stock';

  @override
  String get errorPeriodSettled =>
      'That date is in a settled period and is locked.';

  @override
  String get errorAdvanceLimit =>
      'That would take the advance over this person\'s limit.';

  @override
  String get errorAlreadyPunchedIn => 'You\'re already punched in.';

  @override
  String get errorNotPunchedIn => 'Punch in first.';

  @override
  String get errorInvalidTime => 'Check the phone\'s date and time.';

  @override
  String get navLabour => 'Labour';

  @override
  String get myAttendanceTitle => 'My attendance';

  @override
  String get myNotLinked =>
      'Your login isn\'t linked to a worker or contractor record yet. Ask your office.';

  @override
  String get myEarned => 'Earned';

  @override
  String get myPaid => 'Paid';

  @override
  String get myInProcess => 'In process';

  @override
  String get myAdvance => 'Advance';

  @override
  String get punchIn => 'Punch in';

  @override
  String get punchOut => 'Punch out';

  @override
  String get punchProject => 'Site';

  @override
  String get punchLocating => 'Getting your location…';

  @override
  String get punchNoFix => 'No location fix. The punch will be marked.';

  @override
  String punchOffSite(int distance) {
    return 'You\'re $distance m from the site.';
  }

  @override
  String punchAnywayIn(int seconds) {
    return 'Punch anyway ($seconds)';
  }

  @override
  String get punchAnyway => 'Punch anyway';

  @override
  String get punchSelfie => 'Take a selfie *';

  @override
  String get punchWorkPhoto => 'Photo of the work *';

  @override
  String get punchHeadcount => 'How many workers came? *';

  @override
  String punchPending(int count) {
    return 'Waiting to sync: $count';
  }

  @override
  String punchFailed(String reason) {
    return 'Not saved: $reason';
  }

  @override
  String punchedInSince(String time) {
    return 'Punched in at $time';
  }

  @override
  String get dayPresent => 'Present';

  @override
  String get dayHalf => 'Half day';

  @override
  String get dayPresent15 => '1.5× day';

  @override
  String get dayPresent2 => '2× day';

  @override
  String get dayPresentOt => 'Present + OT';

  @override
  String get dayPaidLeave => 'Paid leave';

  @override
  String get dayWeekOff => 'Week off';

  @override
  String get dayHoliday => 'Holiday';

  @override
  String get dayAbsent => 'Absent';

  @override
  String get dayMissedPunchOut => 'Missed punch-out';

  @override
  String get payModeBank => 'Bank';

  @override
  String get payModeUpi => 'UPI';

  @override
  String get payModeCash => 'Cash';

  @override
  String get payModeCheque => 'Cheque';

  @override
  String get payStatusRequested => 'Requested';

  @override
  String get payStatusPending => 'To pay';

  @override
  String get payStatusPendingVerification => 'Paid – to confirm';

  @override
  String get payStatusConfirmed => 'Confirmed';

  @override
  String get payStatusRejected => 'Rejected';

  @override
  String get labourTabToday => 'Today';

  @override
  String get labourTabPlan => 'Plan';

  @override
  String get labourTabPeople => 'People';

  @override
  String get labourTabPayments => 'Payments';

  @override
  String get labourTabSalary => 'Salary';

  @override
  String get boardEmpty => 'Nobody has punched in or been planned here.';

  @override
  String get boardPlanned => 'Planned';

  @override
  String get boardCrew => 'crew';

  @override
  String boardOffSite(int distance) {
    return 'Off-site $distance m';
  }

  @override
  String get boardWrongSite => 'Wrong site';

  @override
  String get boardNoFix => 'No location';

  @override
  String boardHeadcount(int count) {
    return '$count people';
  }

  @override
  String boardHeadcountConfirmed(int count, int confirmed) {
    return '$count people · confirmed $confirmed';
  }

  @override
  String get boardConfirmHeadcount => 'Confirm headcount';

  @override
  String get boardFlagged => 'Flagged';

  @override
  String boardOtPending(double hours) {
    return 'OT $hours h · not added';
  }

  @override
  String boardOtApproved(double hours) {
    return 'OT $hours h';
  }

  @override
  String get boardCorrect => 'Correct';

  @override
  String boardCorrectTitle(String name) {
    return 'Correct $name';
  }

  @override
  String get boardOtHours => 'OT hours';

  @override
  String get boardApproveOt => 'Approve OT';

  @override
  String get boardClearFlag => 'Clear flag';

  @override
  String get boardMarkCrew => 'Mark crew';

  @override
  String get boardGroupPhoto => 'Group photo *';

  @override
  String boardMarkCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mark $count people',
      one: 'Mark 1 person',
      zero: 'Mark',
    );
    return '$_temp0';
  }

  @override
  String planConflict(String name, String places) {
    return '$name is booked at $places';
  }

  @override
  String get planAnd => 'and';

  @override
  String get planEmpty => 'Nobody planned here yet.';

  @override
  String planChowk(String trade, int count) {
    return '$trade × $count';
  }

  @override
  String get planEdit => 'Edit plan';

  @override
  String get planContractor => 'Contractor';

  @override
  String get planChowkTrade => 'Chowk labour trade';

  @override
  String get planChowkCount => 'Count';

  @override
  String get planAddChowk => 'Add chowk labour';

  @override
  String get peopleSearch => 'Search people or trade';

  @override
  String get peopleAddWorker => 'Add worker';

  @override
  String get peopleEditWorker => 'Edit worker';

  @override
  String get peopleAddContractor => 'Add contractor';

  @override
  String get peopleEmpty => 'No workers or contractors yet.';

  @override
  String peopleDaily(String amount) {
    return '$amount/day';
  }

  @override
  String peopleMonthly(String amount) {
    return '$amount/month';
  }

  @override
  String get peopleTrade => 'Trade';

  @override
  String get peopleDailyWage => 'Daily wage';

  @override
  String get peopleMonthlySalary => 'Monthly salary';

  @override
  String get peopleOtRate => 'OT rate per hour';

  @override
  String get peopleAllowances => 'Allowances per month';

  @override
  String get peopleDeductions => 'Deductions per month';

  @override
  String get peopleMaxAdvance => 'Maximum advance';

  @override
  String get peopleWeeklyOff => 'Weekly off';

  @override
  String get peopleLogin => 'Login (for self punching)';

  @override
  String get peopleNoLogin => 'No login – marked by the site';

  @override
  String get peoplePay => 'Pay / advance';

  @override
  String get peopleSettle => 'Settle up to…';

  @override
  String get wdSun => 'Sun';

  @override
  String get wdMon => 'Mon';

  @override
  String get wdTue => 'Tue';

  @override
  String get wdWed => 'Wed';

  @override
  String get wdThu => 'Thu';

  @override
  String get wdFri => 'Fri';

  @override
  String get wdSat => 'Sat';

  @override
  String get payKindWage => 'Wage';

  @override
  String get payKindAdvance => 'Advance';

  @override
  String get payAmount => 'Amount';

  @override
  String get payReference => 'Reference (UTR, cheque no.)';

  @override
  String get payMarkPaid => 'Mark paid';

  @override
  String get payConfirm => 'Confirm';

  @override
  String get payFilterToPay => 'To pay';

  @override
  String get payFilterToConfirm => 'To confirm';

  @override
  String get payEmpty => 'No payments here.';

  @override
  String get payStageRunning => 'Running bill';

  @override
  String get payStageFinal => 'Final bill';

  @override
  String get settleUpTo => 'Settle up to';

  @override
  String get settleWriteOff => 'Write off the balance';

  @override
  String get settleHelp =>
      'Days and payments up to this date are locked. The balance carries forward unless written off.';

  @override
  String get chowkAdd => 'Add chowk labour';

  @override
  String get chowkRate => 'Rate per person per day (₹)';

  @override
  String get chowkDays => 'Days';

  @override
  String get navMyAttendance => 'Attendance';

  @override
  String get salaryGenerate => 'Generate sheet';

  @override
  String get salaryRegenerate => 'Regenerate';

  @override
  String get salaryMarkPaid => 'Mark paid';

  @override
  String salaryStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'draft': 'Draft',
      'approved': 'Approved',
      'paid': 'Paid',
      'other': '$status',
    });
    return '$_temp0';
  }

  @override
  String get salaryNone => 'No sheet for this month yet.';

  @override
  String get salaryUnits => 'Days';

  @override
  String get salaryGross => 'Gross';

  @override
  String get salaryOt => 'OT';

  @override
  String get salaryAdvance => 'Advance recovered';

  @override
  String get salaryPaidInMonth => 'Already paid';

  @override
  String get salaryNet => 'Net';

  @override
  String get salaryPayslip => 'Payslip';

  @override
  String salaryTotal(String amount) {
    return 'Total net $amount';
  }

  @override
  String pdfPayslipTitle(String name, String month) {
    return 'Payslip · $name · $month';
  }

  @override
  String pdfReportTitle(String name, String month) {
    return 'Attendance · $name · $month';
  }

  @override
  String pdfLedgerTitle(String name) {
    return 'Ledger · $name';
  }

  @override
  String get pdfBalance => 'Balance';

  @override
  String homeOffSite(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count off-site punches today',
      one: '1 off-site punch today',
    );
    return '$_temp0';
  }

  @override
  String homeMissed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count missed punch-outs',
      one: '1 missed punch-out',
    );
    return '$_temp0';
  }

  @override
  String homeDoubleBookings(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count double bookings tomorrow',
      one: '1 double booking tomorrow',
    );
    return '$_temp0';
  }

  @override
  String get punchQueueFull =>
      'Too many punches are waiting to sync. Get a signal, then try again.';

  @override
  String get punchNotSaved =>
      'The punch couldn\'t be saved on this phone. Try again.';

  @override
  String get payVoid => 'Void';

  @override
  String get payVoidTitle => 'Void this payment?';

  @override
  String get peopleLedgerPdf => 'Ledger PDF';

  @override
  String get peopleReportPdf => 'This month\'s attendance PDF';

  @override
  String get errorFirmProfileIncomplete =>
      'Add the firm\'s GSTIN, state and address in Firm settings first.';

  @override
  String get errorInvoiceLocked =>
      'An issued invoice can\'t be edited. Cancel it or raise a credit note.';

  @override
  String get errorOverAllocated => 'That is more than what\'s due.';

  @override
  String get errorDuplicateBill =>
      'This vendor\'s bill number is already entered.';

  @override
  String get ledgerColDate => 'Date';

  @override
  String get ledgerColRef => 'Ref';

  @override
  String get ledgerColDescription => 'Description';

  @override
  String get ledgerColDebit => 'Debit';

  @override
  String get ledgerColCredit => 'Credit';

  @override
  String get ledgerColBalance => 'Balance';

  @override
  String get invTaxInvoice => 'Tax Invoice';

  @override
  String get invProforma => 'Proforma Invoice';

  @override
  String get invCreditNote => 'Credit Note';

  @override
  String get invReceipt => 'Receipt';

  @override
  String get invNumber => 'No.';

  @override
  String get invDate => 'Date';

  @override
  String get invDueDate => 'Due';

  @override
  String get invBillTo => 'Bill to';

  @override
  String get invPlaceOfSupply => 'Place of supply';

  @override
  String get invGstin => 'GSTIN';

  @override
  String get invColItem => 'Item';

  @override
  String get invColHsn => 'HSN/SAC';

  @override
  String get invColQty => 'Qty';

  @override
  String get invColRate => 'Rate';

  @override
  String get invColGst => 'GST';

  @override
  String get invColAmount => 'Amount';

  @override
  String get invTaxable => 'Taxable value';

  @override
  String get invCgst => 'CGST';

  @override
  String get invSgst => 'SGST';

  @override
  String get invIgst => 'IGST';

  @override
  String get invRoundOff => 'Round off';

  @override
  String get invTotal => 'Total';

  @override
  String get invAmountWords => 'Amount in words';

  @override
  String get invBankDetails => 'Bank details';

  @override
  String get invTerms => 'Terms';

  @override
  String invAgainst(String number) {
    return 'Against $number';
  }

  @override
  String invReceivedFrom(String name, String amount) {
    return 'Received from $name the sum of $amount';
  }

  @override
  String get navMoney => 'Money';

  @override
  String get moneyTabExpenses => 'Expenses';

  @override
  String get moneyTabPurchases => 'Purchases';

  @override
  String get moneyTabVendors => 'Vendors';

  @override
  String get moneyTabInvoices => 'Invoices';

  @override
  String get expFilterMine => 'Mine';

  @override
  String get expFilterToApprove => 'To approve';

  @override
  String get expFilterAll => 'All';

  @override
  String get expAdd => 'Add expense';

  @override
  String get expEmpty => 'No expenses yet.';

  @override
  String expPettyBalance(String amount) {
    return 'Petty cash in hand: $amount';
  }

  @override
  String get expStatusSubmitted => 'Submitted';

  @override
  String get expStatusApproved => 'Approved';

  @override
  String get expStatusRejected => 'Rejected';

  @override
  String get expOverBudget => 'Over budget';

  @override
  String get expOverCap => 'Over cap';

  @override
  String get expTitle => 'Expense';

  @override
  String get expProject => 'Project';

  @override
  String get expHead => 'Cost head';

  @override
  String get expAmount => 'Amount (₹)';

  @override
  String get expDate => 'Date';

  @override
  String get expDescription => 'What was it for?';

  @override
  String get expVendor => 'Vendor (optional)';

  @override
  String get expNoVendor => 'No vendor';

  @override
  String get expPetty => 'Paid from petty cash';

  @override
  String get expPhotos => 'Add slip photos';

  @override
  String expPhotoCount(int count) {
    return '$count photos';
  }

  @override
  String get expPhotoNeeded => 'A petty-cash slip needs a photo.';

  @override
  String get purSectionQueue => 'Payment queue';

  @override
  String get purSectionMissing => 'GST bills missing';

  @override
  String get purSectionOrders => 'Orders';

  @override
  String get purSectionPayments => 'Vendor payments';

  @override
  String get purFilterUnbilled => 'Unbilled';

  @override
  String get purFilterAll => 'All';

  @override
  String get purRecordBill => 'Record bill';

  @override
  String get purAddBill => 'Add bill';

  @override
  String get purPay => 'Pay';

  @override
  String purDue(String date) {
    return 'Due $date';
  }

  @override
  String purOverdue(int days) {
    return '$days days overdue';
  }

  @override
  String get purVariance => 'Qty differs';

  @override
  String get purBilled => 'Billed';

  @override
  String get purNothingToPay => 'Nothing to pay.';

  @override
  String get purNothing => 'Nothing here.';

  @override
  String purDeliveredOn(String date) {
    return 'Delivered $date';
  }

  @override
  String get billTitle => 'Purchase bill';

  @override
  String get billNo => 'Bill number';

  @override
  String get billDate => 'Bill date';

  @override
  String get billTypeGst => 'GST bill';

  @override
  String get billTypeNonGst => 'Non-GST bill';

  @override
  String get billVendor => 'Vendor';

  @override
  String get billLineDesc => 'Item';

  @override
  String get billLineQty => 'Qty';

  @override
  String get billLineRate => 'Rate (₹)';

  @override
  String get billLineGst => 'GST %';

  @override
  String get billRateDiffers => 'Rate differs from PO';

  @override
  String get billAddLine => 'Add line';

  @override
  String billTotal(String amount) {
    return 'Total $amount';
  }

  @override
  String get billPhotos => 'Add bill photo';

  @override
  String get payVendorTitle => 'Pay vendor';

  @override
  String get payAmountLabel => 'Amount (₹)';

  @override
  String get payAgainstBills => 'Against bills';

  @override
  String get payNoteLabel => 'Note';

  @override
  String payAdvanceRest(String amount) {
    return '$amount goes as an advance';
  }

  @override
  String get payPaidOn => 'Paid on';

  @override
  String get vendorsAdd => 'Add vendor';

  @override
  String get ageNotDue => 'Not due';

  @override
  String get age1to30 => '1–30';

  @override
  String get age31to60 => '31–60';

  @override
  String get age61to90 => '61–90';

  @override
  String get age90plus => '90+';

  @override
  String get ageAdvance => 'Advance';

  @override
  String get ageOutstanding => 'Outstanding';

  @override
  String get vendorTitle => 'Vendor';

  @override
  String get vendorContact => 'Contact person';

  @override
  String get vendorEmail => 'Email';

  @override
  String get vendorAddress => 'Address';

  @override
  String get vendorCredit => 'Credit days';

  @override
  String get vendorRating => 'Rating';

  @override
  String get vendorNotes => 'Notes';

  @override
  String get vendorBank => 'Bank details';

  @override
  String get vendorBankName => 'Bank';

  @override
  String get vendorAccount => 'Account number';

  @override
  String get vendorIfsc => 'IFSC';

  @override
  String get vendorUpi => 'UPI ID';

  @override
  String get vendorLedger => 'Ledger';

  @override
  String get vendorSettle => 'Settle up to today';

  @override
  String get vendorSettled => 'Settled.';

  @override
  String ledgerTitle(String name) {
    return 'Ledger · $name';
  }

  @override
  String get ledgerFrom => 'From';

  @override
  String get ledgerTo => 'To';

  @override
  String get ledgerPdf => 'PDF';

  @override
  String get ledgerExcel => 'Excel';

  @override
  String get ledgerEmpty => 'No entries in this period.';

  @override
  String get billNoProject => 'No project (store or office)';

  @override
  String get vendorAddFile => 'Add document';

  @override
  String get tabMoney => 'Money';

  @override
  String get invoicesNew => 'New invoice';

  @override
  String get invoicesEmpty => 'No invoices yet.';

  @override
  String get invFilterDraft => 'Drafts';

  @override
  String get invFilterIssued => 'Issued';

  @override
  String get invFilterUnpaid => 'Unpaid';

  @override
  String get invFilterAll => 'All';

  @override
  String get invStatusDraft => 'Draft';

  @override
  String get invStatusIssued => 'Issued';

  @override
  String get invStatusCancelled => 'Cancelled';

  @override
  String get invClientName => 'Client name';

  @override
  String get invClientGstin => 'Client GSTIN';

  @override
  String get invClientAddress => 'Client address';

  @override
  String get invNotes => 'Notes';

  @override
  String get invAddLine => 'Add line';

  @override
  String get invAddMilestone => 'Add milestone';

  @override
  String get invAddVariation => 'Add approved variation';

  @override
  String get invSaveDraft => 'Save draft';

  @override
  String get invIssue => 'Issue';

  @override
  String invIssueConfirm(String date) {
    return 'Issue this invoice dated $date? It can\'t be edited after.';
  }

  @override
  String get invDeleteDraft => 'Delete draft';

  @override
  String get invPdf => 'PDF';

  @override
  String get invCopyLink => 'Copy public link';

  @override
  String get invLinkCopied => 'Link copied.';

  @override
  String get invResetLink => 'Reset link';

  @override
  String get invCancel => 'Cancel invoice';

  @override
  String get invCreditNoteNew => 'Credit note';

  @override
  String get invRecordReceipt => 'Record receipt';

  @override
  String invBalance(String amount) {
    return 'Balance $amount';
  }

  @override
  String invCancelledBecause(String reason) {
    return 'Cancelled: $reason';
  }

  @override
  String get invPublicInvalid => 'This invoice link is no longer valid.';

  @override
  String get invPublicDownload => 'Download PDF';

  @override
  String get invLineDesc => 'Description';

  @override
  String get invLineHsn => 'HSN/SAC';

  @override
  String get invLineUnit => 'Unit';

  @override
  String get invRemoveLine => 'Remove line';

  @override
  String get receiptTitle => 'Record receipt';

  @override
  String get receiptAmount => 'Amount received (₹)';

  @override
  String get receiptDate => 'Received on';

  @override
  String get receiptAgainst => 'Against invoices';

  @override
  String get receiptPdf => 'Receipt PDF';

  @override
  String get receiptCancel => 'Cancel receipt';

  @override
  String get pmBudgetTitle => 'Budget vs spent';

  @override
  String get pmEditBudgets => 'Edit budgets';

  @override
  String pmSpentOf(String spent, String budget) {
    return '$spent of $budget';
  }

  @override
  String pmSpentNoBudget(String spent) {
    return '$spent spent · no budget';
  }

  @override
  String pmCommitted(String amount) {
    return '$amount ordered, not billed';
  }

  @override
  String get pmClient => 'Client';

  @override
  String get pmContract => 'Contract';

  @override
  String get pmInvoiced => 'Invoiced';

  @override
  String get pmReceived => 'Received';

  @override
  String pmBalanceDue(String amount) {
    return 'Balance due $amount';
  }

  @override
  String get pmMilestones => 'Billing milestones';

  @override
  String get pmEditMilestones => 'Edit milestones';

  @override
  String get pmMilestoneName => 'Milestone';

  @override
  String get pmMilestoneAmount => 'Amount (₹)';

  @override
  String get pmAddMilestone => 'Add milestone';

  @override
  String get pmPaid => 'Paid';

  @override
  String pmInvoicedAs(String number) {
    return 'Invoiced · $number';
  }

  @override
  String get pmInvoices => 'Invoices';

  @override
  String get pmReceipts => 'Receipts';

  @override
  String get pmClientLedger => 'Client ledger';

  @override
  String get pmProjectLedger => 'Project ledger';

  @override
  String get firmSettings => 'Firm settings';

  @override
  String get firmLegalName => 'Legal name (on invoices)';

  @override
  String get firmAddress => 'Address';

  @override
  String get firmPhone => 'Phone';

  @override
  String get firmEmail => 'Email';

  @override
  String get firmGstin => 'GSTIN';

  @override
  String get firmState => 'State';

  @override
  String get firmBankName => 'Bank';

  @override
  String get firmBankAccount => 'Account number';

  @override
  String get firmBankIfsc => 'IFSC';

  @override
  String get firmUpi => 'UPI ID';

  @override
  String get firmTerms => 'Invoice terms';

  @override
  String get firmExpenseCap => 'Flag single expenses above (₹)';

  @override
  String get firmLogo => 'Upload logo';

  @override
  String get firmSaved => 'Saved.';

  @override
  String homeMoneyExpenses(int count) {
    return '$count expenses to approve';
  }

  @override
  String homeMoneyOverBudget(int count) {
    return '$count heads over budget';
  }

  @override
  String homeMoneyBillsDue(int count) {
    return '$count bills due this week';
  }

  @override
  String homeMoneyBillsOverdue(int count) {
    return '$count bills overdue';
  }

  @override
  String homeMoneyMissingGst(int count) {
    return '$count GST bills missing';
  }

  @override
  String homeMoneyToConfirm(int count) {
    return '$count payments to confirm';
  }

  @override
  String homeMoneyInvoicesOverdue(int count) {
    return '$count invoices overdue';
  }

  @override
  String get invOverdue => 'Overdue';

  @override
  String get applyAdvance => 'Apply to bills';

  @override
  String get applyReceipt => 'Apply to invoices';

  @override
  String applyLeft(String amount) {
    return '$amount available';
  }

  @override
  String get settleTitle => 'Settle vendor';

  @override
  String get settleBody =>
      'Records the balance up to this date and locks this vendor\'s bills and payments on or before it. It can\'t be undone.';

  @override
  String vendorSettleUpTo(String date) {
    return 'Up to $date';
  }

  @override
  String get errorAlreadySubmitted =>
      'This report is already submitted. Reopen it first.';

  @override
  String get dprTitle => 'Daily progress report';

  @override
  String get dprSectionManpower => 'Manpower';

  @override
  String get dprSectionWork => 'Work done';

  @override
  String get dprSectionMaterial => 'Material received and used';

  @override
  String get dprSectionIssues => 'Issues and hindrances';

  @override
  String get dprSectionSafety => 'Safety';

  @override
  String get dprSectionTomorrow => 'Tomorrow\'s plan';

  @override
  String dprPlannedPresent(int planned, int present) {
    return 'Planned $planned · Present $present';
  }

  @override
  String dprSubmittedBy(String name, String when) {
    return 'Submitted by $name on $when';
  }

  @override
  String get dprStatusDraft => 'Draft';

  @override
  String get dprStatusSubmitted => 'Submitted';

  @override
  String get dprWeather => 'Weather';

  @override
  String get dprManpowerNote => 'Manpower note';

  @override
  String get dprHindrances => 'Hindrances';

  @override
  String get dprSafetyNotes => 'Safety notes';

  @override
  String get dprTomorrowNote => 'Notes for tomorrow';

  @override
  String get dprNothing => 'Nothing recorded';

  @override
  String get dprNotMarked => 'Not marked';

  @override
  String get dprYes => 'Yes';

  @override
  String get dprReceived => 'Received';

  @override
  String get dprUsed => 'Used';

  @override
  String get dprNewToday => 'new today';

  @override
  String get dprColName => 'Name';

  @override
  String get dprColPlanned => 'Planned';

  @override
  String get dprColAttendance => 'Attendance';

  @override
  String get dprColActivity => 'Activity';

  @override
  String get dprColProgress => 'Progress';

  @override
  String get dprColNote => 'Note';

  @override
  String get dprColBy => 'By';

  @override
  String get dprColPhotos => 'Photos';

  @override
  String get dprColMovement => 'Movement';

  @override
  String get dprColItem => 'Item';

  @override
  String get dprColQty => 'Qty';

  @override
  String get dprColTransport => 'Transport and machines';

  @override
  String get dprColStatus => 'Status';

  @override
  String get dprColIssue => 'Issue';

  @override
  String get dprColOwner => 'Owner';

  @override
  String get dprColKind => 'Kind';

  @override
  String get dprKindWorker => 'Worker';

  @override
  String get dprKindContractor => 'Contractor';

  @override
  String get dprKindChowk => 'Chowk';

  @override
  String get alertBudgetCrossed => 'Budget crossed';

  @override
  String get alertOffSitePunch => 'Off-site punch';

  @override
  String get alertMissedPunchOut => 'Missed punch-out';

  @override
  String get alertLowStock => 'Low stock';

  @override
  String get alertOverdueSnag => 'Overdue snag';

  @override
  String get planTodaysDpr => 'Today\'s DPR';

  @override
  String get planRequestTransport => 'Request transport / machine';

  @override
  String get transportTitle => 'Transport and machines';

  @override
  String get transportNew => 'New transport request';

  @override
  String get transportEditTitle => 'Edit transport request';

  @override
  String get transportFilterMine => 'Mine';

  @override
  String get transportFilterToApprove => 'To approve';

  @override
  String get transportFilterOpen => 'Open';

  @override
  String get transportFilterAll => 'All';

  @override
  String get transportNone => 'No transport requests here.';

  @override
  String transportNeededOn(String date) {
    return 'Needed $date';
  }

  @override
  String get transportNeededOnLabel => 'Needed on';

  @override
  String get transportKindTransport => 'Transport';

  @override
  String get transportKindMachine => 'Machine';

  @override
  String get transportKindTool => 'Tool';

  @override
  String get transportStatusDraft => 'Draft';

  @override
  String get transportStatusPendingApproval => 'Pending approval';

  @override
  String get transportStatusApproved => 'Approved';

  @override
  String get transportStatusAssigned => 'Assigned';

  @override
  String get transportStatusInProgress => 'Picked up';

  @override
  String get transportStatusCompleted => 'Completed';

  @override
  String get transportStatusRejected => 'Rejected';

  @override
  String get transportStatusCancelled => 'Cancelled';

  @override
  String get transportProject => 'Project';

  @override
  String get transportWhat => 'What is needed';

  @override
  String get transportDetails => 'Details';

  @override
  String get transportFrom => 'From';

  @override
  String get transportTo => 'To';

  @override
  String get transportQty => 'Quantity (optional)';

  @override
  String get transportDays => 'Days needed';

  @override
  String get transportActivity => 'For activity';

  @override
  String get transportNoActivity => 'No activity';

  @override
  String get transportSaveDraft => 'Save draft';

  @override
  String get transportSubmit => 'Submit for approval';

  @override
  String get transportEdit => 'Edit';

  @override
  String get transportApprove => 'Approve';

  @override
  String get transportReject => 'Reject';

  @override
  String get transportRejectTitle => 'Reject this request?';

  @override
  String get transportRejectReason => 'Reason';

  @override
  String get transportAssign => 'Assign';

  @override
  String get transportReassign => 'Change vendor';

  @override
  String transportAssignTitle(String number) {
    return 'Assign $number';
  }

  @override
  String get transportVendorLabel => 'Vendor';

  @override
  String get transportRiderLabel => 'Rider (optional)';

  @override
  String get transportNoRider => 'No rider';

  @override
  String get transportAmountLabel => 'Agreed amount (optional)';

  @override
  String get transportPickedUp => 'Picked up';

  @override
  String get transportCompleted => 'Completed';

  @override
  String get transportPhotoHelp => 'Take at least one photo as proof.';

  @override
  String get transportAddPhoto => 'Add photo';

  @override
  String get transportCancel => 'Cancel request';

  @override
  String transportCancelTitle(String number) {
    return 'Cancel $number?';
  }

  @override
  String transportQtyValue(String qty) {
    return 'Quantity $qty';
  }

  @override
  String transportDaysValue(String days) {
    return '$days days';
  }

  @override
  String transportForActivity(String activity) {
    return 'For $activity';
  }

  @override
  String transportRaisedBy(String name) {
    return 'Raised by $name';
  }

  @override
  String transportVendor(String name) {
    return 'Vendor: $name';
  }

  @override
  String transportRider(String name) {
    return 'Rider: $name';
  }

  @override
  String transportAmount(String amount) {
    return 'Agreed $amount';
  }

  @override
  String transportPickedUpAt(String when) {
    return 'Picked up $when';
  }

  @override
  String transportCompletedAt(String when) {
    return 'Completed $when';
  }

  @override
  String transportRejectedBecause(String reason) {
    return 'Rejected: $reason';
  }

  @override
  String get transportPickupPhotos => 'Pickup photos';

  @override
  String get transportDropPhotos => 'Drop photos';

  @override
  String get dprPrevDay => 'Previous day';

  @override
  String get dprNextDay => 'Next day';

  @override
  String get dprShared => 'Shared with client';

  @override
  String get dprSavedOnPhone => 'Saved on this phone';

  @override
  String get dprSaved => 'Report saved';

  @override
  String get dprSubmit => 'Submit';

  @override
  String get dprSubmitTitle => 'Submit this report?';

  @override
  String get dprSubmitHelp =>
      'The report is frozen as it is now. An approver can reopen it.';

  @override
  String get dprReopen => 'Reopen';

  @override
  String get dprShareWithClient => 'Share with client';

  @override
  String get dprPdf => 'PDF';

  @override
  String get dprOpenProject => 'Open project';

  @override
  String get dprLogProgress => 'Log progress';

  @override
  String get dprRecordUse => 'Record material used';

  @override
  String get navReports => 'Reports';

  @override
  String get inboxTitle => 'Notifications';

  @override
  String get inboxMarkAllRead => 'Mark all read';

  @override
  String get inboxEmpty =>
      'Nothing here yet. Alerts about your projects will appear here.';

  @override
  String get notificationSettings => 'Notification settings';

  @override
  String get notificationSettingsHelp =>
      'Choose how you hear about each kind of alert. Email goes to the address on your account.';

  @override
  String get notificationInApp => 'In the app';

  @override
  String get notificationEmail => 'By email';

  @override
  String get notificationEmailNeedsInApp =>
      'Turn on in-app alerts to get emails too.';

  @override
  String get dashOwnerTitle => 'Firm overview';

  @override
  String get dashPmTitle => 'Your projects';

  @override
  String get dashSiteTitle => 'Site today';

  @override
  String get dashAccountsTitle => 'Accounts';

  @override
  String dashSpent(String spent) {
    return '$spent spent';
  }

  @override
  String dashSpentOf(String spent, String budget) {
    return '$spent spent of $budget';
  }

  @override
  String get dashApprovals => 'Waiting for approval';

  @override
  String dashApproveMaterials(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count material requests',
      one: '1 material request',
    );
    return '$_temp0';
  }

  @override
  String dashApproveTransport(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count transport requests',
      one: '1 transport request',
    );
    return '$_temp0';
  }

  @override
  String dashApproveExpenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses',
      one: '1 expense',
    );
    return '$_temp0';
  }

  @override
  String dashApproveContractors(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count contractor payment requests',
      one: '1 contractor payment request',
    );
    return '$_temp0';
  }

  @override
  String dashVendorDue7d(String amount) {
    return 'Vendor bills due in 7 days: $amount';
  }

  @override
  String dashClientDue(String amount) {
    return 'Client balance due: $amount';
  }

  @override
  String dashToConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count payments to confirm',
      one: '1 payment to confirm',
    );
    return '$_temp0';
  }

  @override
  String dashExpensesMonth(String amount) {
    return 'Expenses this month: $amount';
  }

  @override
  String dashStockLow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items low on stock',
      one: '1 item low on stock',
    );
    return '$_temp0';
  }

  @override
  String get dashWaiting2d => 'Waiting more than 2 days';

  @override
  String dashDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get dashNoProjects => 'You are not on any live project.';

  @override
  String get dashSlipping => 'Slipping activities';

  @override
  String dashDaysLate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days late',
      one: '1 day late',
    );
    return '$_temp0';
  }

  @override
  String get dashTodaysPlan => 'Today\'s plan';

  @override
  String get dashNothingPlanned => 'Nobody planned for today.';

  @override
  String get dashOpenIssues => 'Open issues';

  @override
  String dashOpenDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'open $count days',
      one: 'open 1 day',
      zero: 'opened today',
    );
    return '$_temp0';
  }

  @override
  String dashVendorOutstanding(String amount) {
    return 'Owed to vendors: $amount';
  }

  @override
  String dashVendorOverdue(String amount) {
    return '$amount overdue';
  }

  @override
  String dashUnverifiedVendor(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count vendor payments to verify',
      one: '1 vendor payment to verify',
    );
    return '$_temp0';
  }

  @override
  String dashUnverifiedLabour(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count labour payments to verify',
      one: '1 labour payment to verify',
    );
    return '$_temp0';
  }

  @override
  String dashGstMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count GST bills missing',
      one: '1 GST bill missing',
    );
    return '$_temp0';
  }

  @override
  String dashBillPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count deliveries waiting for their bills',
      one: '1 delivery waiting for its bill',
    );
    return '$_temp0';
  }

  @override
  String get dashAllClear => 'Nothing waiting.';

  @override
  String get reportsTitle => 'Reports';

  @override
  String get reportKindProjectSummary => 'Project summary';

  @override
  String get reportKindSpend => 'Spend by head';

  @override
  String get reportKindPayments => 'Payments register';

  @override
  String get reportKindAttendance => 'Attendance';

  @override
  String get reportKindDpr => 'Daily progress report';

  @override
  String get reportFreqDaily => 'Daily';

  @override
  String get reportFreqWeekly => 'Weekly';

  @override
  String get reportFreqMonthly => 'Monthly';

  @override
  String get reportPickProject => 'Pick a project to see its report.';

  @override
  String get reportExcel => 'Excel';

  @override
  String get reportEmpty => 'Nothing in this period.';

  @override
  String get schedulesTitle => 'Emailed reports';

  @override
  String get schedulesHelp =>
      'Reports are sent as a PDF for the period just ended: yesterday, last week (Monday to Sunday) or last month.';

  @override
  String get schedulesNone => 'No reports are scheduled.';

  @override
  String get scheduleNew => 'New schedule';

  @override
  String get scheduleEdit => 'Edit schedule';

  @override
  String get scheduleReport => 'Report';

  @override
  String get scheduleFrequency => 'How often';

  @override
  String get scheduleProject => 'Project';

  @override
  String get scheduleRecipients => 'Send to';

  @override
  String get scheduleRecipientsHelp =>
      'Type an email address and press Enter. Up to 20.';

  @override
  String get scheduleBadEmail => 'Fix or remove the addresses marked in red.';

  @override
  String get scheduleSendHour => 'Send at';

  @override
  String get scheduleActive => 'Active';

  @override
  String get moveConsumption => 'Used on site';

  @override
  String get errorDuplicateLead =>
      'A lead with this phone number already exists.';

  @override
  String get errorApprovalsPending =>
      'This activity waits for client approvals.';

  @override
  String get errorSignoffPending =>
      'The client hasn\'t signed off the handover yet.';

  @override
  String get errorApprovalLocked =>
      'This item is approved and locked. Raise a change instead.';

  @override
  String get alertLeadFollowUp => 'Lead follow-ups';

  @override
  String get alertApprovalPending => 'Design approvals waiting';

  @override
  String get alertApprovalOverdue => 'Overdue design approvals';

  @override
  String get navLeads => 'Leads';

  @override
  String get leadsTitle => 'Leads';

  @override
  String get leadsToday => 'Today';

  @override
  String get leadsTomorrow => 'Tomorrow';

  @override
  String get leadsOverdue => 'Overdue';

  @override
  String get leadsOpen => 'Open';

  @override
  String get leadsAll => 'All';

  @override
  String get leadsSearch => 'Search name, phone or tag';

  @override
  String get leadsNone => 'No leads here.';

  @override
  String get leadsImport => 'Import leads';

  @override
  String get leadsExport => 'Export CSV';

  @override
  String get leadNew => 'New lead';

  @override
  String get leadEdit => 'Edit lead';

  @override
  String get leadName => 'Name';

  @override
  String get leadPhone => 'Phone';

  @override
  String get leadEmail => 'Email';

  @override
  String get leadSource => 'Source';

  @override
  String get leadStage => 'Stage';

  @override
  String get leadFollowUp => 'Follow-up date';

  @override
  String get leadFollowUpNote => 'Follow-up note';

  @override
  String get leadLocation => 'Location';

  @override
  String get leadTags => 'Tags';

  @override
  String get leadTagsHelp => 'Tags (comma-separated)';

  @override
  String get leadProjectType => 'Project type';

  @override
  String get leadAreaLabel => 'Area (sq ft)';

  @override
  String get leadBudgetLabel => 'Budget';

  @override
  String get leadOwnerLabel => 'Owner';

  @override
  String get leadNotSet => 'Not set';

  @override
  String leadLastCall(String outcome) {
    return 'Last call: $outcome';
  }

  @override
  String leadFrom(String source) {
    return 'From $source';
  }

  @override
  String leadArea(String area) {
    return '$area sq ft';
  }

  @override
  String leadBudget(String amount) {
    return 'Budget $amount';
  }

  @override
  String leadOwner(String name) {
    return 'Owner: $name';
  }

  @override
  String get leadLostTitle => 'Mark as lost';

  @override
  String get leadLostReason => 'Why was it lost?';

  @override
  String leadLostBecause(String reason) {
    return 'Lost: $reason';
  }

  @override
  String get leadNoFollowUp => 'No follow-up set';

  @override
  String leadFollowUpOn(String date) {
    return 'Follow up on $date';
  }

  @override
  String get leadCall => 'Call';

  @override
  String get leadWhatsapp => 'WhatsApp';

  @override
  String get leadWhatsappPick => 'Pick a message';

  @override
  String get leadWhatsappBlank => 'Blank message';

  @override
  String get leadLogCall => 'Log call';

  @override
  String get leadCallNote => 'Note';

  @override
  String get leadNextFollowUp => 'Next follow-up';

  @override
  String get leadConvert => 'Convert to project';

  @override
  String get leadConvertTitle => 'Convert to a project';

  @override
  String get leadConvertHelp =>
      'Creates the project with this client\'s details and invites the client to the portal.';

  @override
  String get leadProjectName => 'Project name';

  @override
  String get leadProjectStart => 'Start date';

  @override
  String get leadSiteAddress => 'Site address';

  @override
  String get leadOpenProject => 'Open project';

  @override
  String get leadCalls => 'Calls';

  @override
  String get leadNoCalls => 'No calls yet.';

  @override
  String get leadStageNew => 'New';

  @override
  String get leadStageContacted => 'Contacted';

  @override
  String get leadStageSiteVisit => 'Site visit';

  @override
  String get leadStageDesignPresented => 'Design presented';

  @override
  String get leadStageQuotationSent => 'Quotation sent';

  @override
  String get leadStageNegotiation => 'Negotiation';

  @override
  String get leadStageWon => 'Won';

  @override
  String get leadStageLost => 'Lost';

  @override
  String get callConnected => 'Connected';

  @override
  String get callNoAnswer => 'No answer';

  @override
  String get callBusy => 'Busy';

  @override
  String get callCallback => 'Call back';

  @override
  String get callNotInterested => 'Not interested';

  @override
  String get callWrongNumber => 'Wrong number';

  @override
  String get leadImportHelp =>
      'Pick a CSV or Excel file with a name and a phone column. Numbers already in your leads are reported, not added.';

  @override
  String get leadImportPick => 'Pick a file';

  @override
  String leadImportResult(int added, int duplicates, int skipped) {
    return '$added added · $duplicates duplicates · $skipped skipped';
  }

  @override
  String leadImportDuplicate(String phone) {
    return 'Already a lead: $phone';
  }

  @override
  String get leadImportInvalid => 'Skipped: no name or a bad phone number';

  @override
  String get templatesNone => 'No templates yet.';

  @override
  String get templateNew => 'New template';

  @override
  String get templateEdit => 'Edit template';

  @override
  String get templateBody => 'Message';

  @override
  String templateBodyHelp(String a, String b) {
    return '$a and $b are filled in when you send.';
  }

  @override
  String get msgTemplatesTitle => 'Message templates';

  @override
  String get msgTemplateName => 'Name';

  @override
  String get tabApprovals => 'Approvals';

  @override
  String get approvalsTitle => 'Design approval';

  @override
  String get approvalsNone => 'No approval items yet.';

  @override
  String get approvalNew => 'New approval item';

  @override
  String get approvalTitle => 'Title';

  @override
  String get approvalRoom => 'Room';

  @override
  String get approvalDue => 'Due date';

  @override
  String approvalDueOn(String date) {
    return 'Due $date';
  }

  @override
  String get approvalBlocks => 'Block linked activities';

  @override
  String get approvalBlocksHelp =>
      'Linked activities can\'t start until this is approved.';

  @override
  String get approvalSaveDetails => 'Save details';

  @override
  String approvalRevision(int n) {
    return 'Revision R$n';
  }

  @override
  String get approvalNoOptions => 'No options in this revision yet.';

  @override
  String get approvalAddOption => 'Add option';

  @override
  String get approvalSend => 'Send to client';

  @override
  String get approvalChange => 'Change after approval';

  @override
  String get approvalChangeHelp =>
      'This raises a variation (it may carry a cost) and reopens the item for a new revision.';

  @override
  String get approvalChangeReason => 'What changes and why';

  @override
  String get approvalChangeAmount => 'Extra cost';

  @override
  String get approvalChangeConfirm => 'Raise change';

  @override
  String get approvalChangeDone =>
      'Variation created; the item is open for the next revision.';

  @override
  String get approvalOverdue => 'Overdue';

  @override
  String approvalApprovedOn(String when, String option) {
    return 'Approved $when · $option';
  }

  @override
  String approvalPriceDiff(String amount) {
    return 'Price difference $amount';
  }

  @override
  String get approvalOptionLabel => 'Option name';

  @override
  String get approvalOptionCode => 'Code or shade number';

  @override
  String get approvalOptionBrand => 'Brand';

  @override
  String get approvalOptionPrice => 'Price difference (optional, − for less)';

  @override
  String get approvalOptionNotes => 'Notes';

  @override
  String get approvalAddPhoto => 'Add photos';

  @override
  String get approvalAddFile => 'Add PDF';

  @override
  String get approvalStatusDraft => 'Draft';

  @override
  String get approvalStatusPending => 'Waiting for client';

  @override
  String get approvalStatusApproved => 'Approved';

  @override
  String get approvalStatusChanges => 'Changes asked';

  @override
  String get approvalStatusRejected => 'Rejected';

  @override
  String get approvalCatLayout => 'Layout';

  @override
  String get approvalCatRender => '3D render';

  @override
  String get approvalCatLaminate => 'Laminate';

  @override
  String get approvalCatVeneer => 'Veneer';

  @override
  String get approvalCatTile => 'Tile';

  @override
  String get approvalCatStone => 'Stone';

  @override
  String get approvalCatPaint => 'Paint shade';

  @override
  String get approvalCatHardware => 'Hardware';

  @override
  String get approvalCatFabric => 'Fabric';

  @override
  String get approvalCatLight => 'Light fixture';

  @override
  String get approvalCatOther => 'Other';

  @override
  String get approvalRespApproved => 'Approved';

  @override
  String get approvalRespRejected => 'Rejected';

  @override
  String get approvalRespChanges => 'Asked for changes';

  @override
  String homeOverdueApprovals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count approvals overdue',
      one: '1 approval overdue',
    );
    return '$_temp0';
  }

  @override
  String approvalOverdueRow(String title, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$title · $_temp0 overdue';
  }

  @override
  String get portalTitle => 'Your project';

  @override
  String get portalWelcome => 'Your projects';

  @override
  String get portalNoProjects => 'No projects are shared with you yet.';

  @override
  String portalNext(String activity) {
    return 'Next: $activity';
  }

  @override
  String portalNextOn(String activity, String date) {
    return 'Next: $activity · $date';
  }

  @override
  String portalPendingApprovals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count approvals waiting for you',
      one: '1 approval waiting for you',
    );
    return '$_temp0';
  }

  @override
  String get portalTabProgress => 'Progress';

  @override
  String get portalTabPhotos => 'Photos';

  @override
  String get portalTabReports => 'Reports';

  @override
  String get portalTabMoney => 'Payments';

  @override
  String get portalTabChanges => 'Changes';

  @override
  String get portalTabApprovals => 'Approvals';

  @override
  String get portalTabHandover => 'Handover';

  @override
  String get portalTabComments => 'Comments';

  @override
  String portalComplete(int pct) {
    return '$pct % complete';
  }

  @override
  String get portalUpcoming => 'Coming up';

  @override
  String get portalNoPhotos => 'No photos yet.';

  @override
  String get portalNoReports => 'No reports shared yet.';

  @override
  String portalBalanceDue(String amount) {
    return 'Balance due $amount';
  }

  @override
  String get portalInvoices => 'Invoices';

  @override
  String get portalNoInvoices => 'No invoices yet.';

  @override
  String portalInvoiceBalance(String amount) {
    return '$amount due';
  }

  @override
  String get portalPayments => 'Payments received';

  @override
  String get portalNoPayments => 'No payments recorded yet.';

  @override
  String get portalNoChanges => 'No changes so far.';

  @override
  String get portalApprove => 'Approve';

  @override
  String get portalReject => 'Reject';

  @override
  String get portalApproved => 'Approved';

  @override
  String get portalRejected => 'Rejected';

  @override
  String get portalRejectChange => 'Reject this change?';

  @override
  String get portalReason => 'Tell the team why';

  @override
  String get portalNoApprovals => 'Nothing to approve.';

  @override
  String get portalSnagList => 'Snag list';

  @override
  String get portalNoSnags => 'No snags listed.';

  @override
  String get portalSnagSignoff => 'Snag list sign-off';

  @override
  String get portalHandoverSignoff => 'Final handover sign-off';

  @override
  String get portalSnagsOpen => 'Snags still open';

  @override
  String get portalSignedOff => 'Signed off';

  @override
  String get portalNotSignedOff => 'Not signed off';

  @override
  String get portalAccept => 'Accept';

  @override
  String get portalNotYet => 'Not yet';

  @override
  String get portalWhatsMissing => 'What is missing?';

  @override
  String get portalNoComments => 'No comments yet.';

  @override
  String get portalCommentHint => 'Write to the team';

  @override
  String get portalSend => 'Send';

  @override
  String get portalApproveOption => 'Approve this option';

  @override
  String get portalAskChanges => 'Ask for changes';

  @override
  String get portalWaitingForDesigner =>
      'Your answer is with the designer; a new revision will come here.';

  @override
  String get commentsClientVisible => 'Client can see this';

  @override
  String get commentsShareWithClient => 'Visible to the client';

  @override
  String get errorOverBilled =>
      'More than the measured quantity would be billed.';

  @override
  String get tabBoq => 'BOQ';

  @override
  String get boqImport => 'Import BOQ';

  @override
  String get boqRunningBill => 'Running bill';

  @override
  String get boqNone => 'No BOQ lines yet. Import the client\'s BOQ to start.';

  @override
  String get boqUncategorised => 'Other items';

  @override
  String boqContractTotal(String amount) {
    return 'Contract $amount';
  }

  @override
  String boqDoneTotal(String amount) {
    return 'Done $amount';
  }

  @override
  String boqBilledTotal(String amount) {
    return 'Billed $amount';
  }

  @override
  String boqChanges(String qty) {
    return 'changes $qty';
  }

  @override
  String boqBilledQty(String qty, String unit) {
    return 'billed $qty $unit';
  }

  @override
  String boqLineMoney(String rate, String contract, String done) {
    return '$rate each · contract $contract · done $done';
  }

  @override
  String get boqMeasure => 'Measure';

  @override
  String get boqChangeOrder => 'Change order';

  @override
  String get boqHistory => 'MB history';

  @override
  String get boqChangeDone => 'Change order created as a draft variation.';

  @override
  String boqMeasureTitle(String item) {
    return 'Measure · $item';
  }

  @override
  String boqMeasured(String done, String contract, String unit) {
    return 'Measured $done of $contract $unit';
  }

  @override
  String get boqQty => 'Quantity';

  @override
  String get boqMeasuredOn => 'Measured on';

  @override
  String get boqNote => 'Note';

  @override
  String get boqChangeTitle => 'Title (optional)';

  @override
  String get boqChangeQty => 'Quantity change (− to reduce)';

  @override
  String get boqChangeAmount => 'Amount (optional)';

  @override
  String boqChangeDefault(String amount) {
    return 'Default $amount';
  }

  @override
  String get boqRunningBillHelp =>
      'Bill measured work that isn\'t billed yet. The bill opens as an invoice draft for accounts to check and issue.';

  @override
  String boqBillable(String qty, String unit) {
    return '$qty $unit billable';
  }

  @override
  String get boqGstRate => 'GST rate';

  @override
  String get boqCreateBill => 'Create bill draft';

  @override
  String boqMbHistory(String item) {
    return 'Measurement Book · $item';
  }

  @override
  String get boqMbNone => 'Nothing measured yet.';

  @override
  String get boqImportHelp =>
      'Pick the client\'s BOQ as an .xlsx file. Item, unit and quantity are needed; rate or amount is optional. Your column choices are remembered for the next file in this format.';

  @override
  String get boqImportPick => 'Pick a BOQ file';

  @override
  String boqRowsReady(int count) {
    return '$count rows ready';
  }

  @override
  String get boqTargetNewPhase => 'Into a new \"BOQ items\" phase';

  @override
  String get boqTargetPhase => 'Into a phase';

  @override
  String get boqTargetActivity => 'Under an activity, as sub-tasks';

  @override
  String get boqImportGo => 'Import';

  @override
  String boqImportResult(int added, int skipped, int mismatched) {
    return '$added added · $skipped skipped · $mismatched rate ≠ amount';
  }

  @override
  String boqImportInvalid(int n) {
    return 'Row $n skipped: item, unit and a quantity above 0 are needed';
  }

  @override
  String boqImportMismatch(int n) {
    return 'Row $n: rate × quantity doesn\'t match the amount; the rate was kept';
  }

  @override
  String get boqOpenTab => 'Open the BOQ';

  @override
  String get boqColItem => 'Item';

  @override
  String get boqColUnit => 'Unit';

  @override
  String get boqColQty => 'Quantity';

  @override
  String get boqColCode => 'Code';

  @override
  String get boqColCategory => 'Category';

  @override
  String get boqColDescription => 'Description';

  @override
  String get boqColRoom => 'Room';

  @override
  String get boqColRate => 'Rate';

  @override
  String get boqColAmount => 'Amount';

  @override
  String get tallyTitle => 'Tally export';

  @override
  String get tallyLedgers => 'Ledger names';

  @override
  String get tallySales => 'Sales';

  @override
  String get tallyPurchase => 'Purchase';

  @override
  String get tallyPayment => 'Payment';

  @override
  String get tallyReceipt => 'Receipt';

  @override
  String get tallyJournal => 'Journal (wages)';

  @override
  String get tallyIncludeExported => 'Include already exported';

  @override
  String tallyVoucherCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count vouchers',
      one: '1 voucher',
    );
    return '$_temp0';
  }

  @override
  String tallyTotal(String amount) {
    return 'Total $amount';
  }

  @override
  String tallyUnmappedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ledgers not mapped',
      one: '1 ledger not mapped',
    );
    return '$_temp0';
  }

  @override
  String get tallyMapLedgers => 'Map ledger names';

  @override
  String get tallyExportXml => 'Export Tally XML';

  @override
  String get tallyDayBook => 'Day book (Excel)';

  @override
  String tallyExported(int logged, int skipped) {
    return 'Exported: $logged logged, $skipped already exported';
  }

  @override
  String get tallyLog => 'Export log';

  @override
  String get tallyLogNone => 'Nothing exported yet.';

  @override
  String tallyLogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get tallyLedgersHelp =>
      'Type the ledger name as it is in your Tally. Leave it blank to use the name shown.';

  @override
  String get tallyLedgerSaved => 'Ledger name saved';

  @override
  String get tallyKindVendors => 'Vendors';

  @override
  String get tallyKindWorkers => 'Workers';

  @override
  String get tallyKindContractors => 'Contractors';

  @override
  String get tallyKindClients => 'Clients (projects)';

  @override
  String get tallyKindCostHeads => 'Cost heads';

  @override
  String get tallyKindFixed => 'Bank, cash, GST and others';

  @override
  String get boqBillSentToAccounts =>
      'Bill draft created and sent to accounts to check and issue.';

  @override
  String get errorAiLimitReached =>
      'Your firm has used this month\'s AI requests.';

  @override
  String get errorAiFailed =>
      'Couldn\'t get an AI draft. Try again, or fill it in yourself.';

  @override
  String get aiSetupStart => 'Plan with AI';

  @override
  String get aiSetupTitle => 'Plan a project with AI';

  @override
  String get aiBrief => 'Brief';

  @override
  String get aiBriefHint =>
      'Rooms, scope, area, budget and dates, in a few lines';

  @override
  String get aiPropose => 'Propose a plan';

  @override
  String get aiProposalTitle => 'Proposed plan';

  @override
  String get aiProposalHelp =>
      'Check the plan: untick optional work to skip it, change the days, remove added activities. Nothing is saved until you create the project.';

  @override
  String get aiDays => 'Days';

  @override
  String get aiAdded => 'Added activities';

  @override
  String get aiBudget => 'Budget split';

  @override
  String get aiCreateProject => 'Create project';

  @override
  String get ownerColAi => 'AI';

  @override
  String ownerAiShort(int count) {
    return 'AI $count';
  }

  @override
  String get ownerAiLimits => 'AI limits';

  @override
  String get ownerAiLimitsHelp =>
      'AI requests a firm on each plan can make per month.';

  @override
  String get dprWorkDone => 'Work done today';

  @override
  String get aiDraft => 'Draft with AI';

  @override
  String get billAiRead => 'Read bill photo';

  @override
  String get billAiReadPdf => 'Read bill PDF';

  @override
  String billAiVendorHint(String name, String gstin) {
    return 'On the bill: $name ($gstin). Pick the vendor, or add it first.';
  }

  @override
  String get requestAi => 'From a note or photo';

  @override
  String get requestAiHint =>
      'What\'s needed, e.g. 12 sheets 18mm ply, 50 m edge band. Tap the keyboard mic to speak.';

  @override
  String get requestAiPhotos => 'Add photos';

  @override
  String get requestAiGo => 'Draft lines';

  @override
  String requestNotInCatalogue(String name) {
    return 'Not in catalogue: $name';
  }

  @override
  String get requestPickItem => 'Pick item';

  @override
  String get requestPickSearch => 'Search the catalogue';

  @override
  String get askTitle => 'Ask IPMAPP';

  @override
  String get askHelp =>
      'Ask about your firm\'s projects, money and site work in plain English. Answers use only what you can see in the app.';

  @override
  String askUsage(int used, int limit) {
    return '$used of $limit AI requests used this month';
  }

  @override
  String get askHint => 'e.g. What is pending payment for Sharma Residence?';

  @override
  String get askSend => 'Ask';

  @override
  String get askFailed => 'Couldn\'t answer that. Try rephrasing.';

  @override
  String get homeAskTileBody =>
      'Questions about your projects and money, in plain English';

  @override
  String get aiEditBrief => 'Edit brief';
}
