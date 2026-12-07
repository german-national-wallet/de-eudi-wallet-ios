//
//  CredentialDetailsHeader.swift
//  feature-dashboard
//

import SwiftUI
import logic_resources
import logic_ui

struct CredentialDetailsHeader: View {

  private enum Layout {
    static let cardHeight: CGFloat = 90
    static let logoPanelWidth: CGFloat = 100
    static let logoMaxWidth: CGFloat = 80
    static let logoMaxHeight: CGFloat = 60
    static let logoPadding: CGFloat = DSStyle.Spacers.SPACING_MEDIUM_SMALL
    static let logoTopPadding: CGFloat = DSStyle.Spacers.SPACING_SMALL
    static let localLogoSize: CGFloat = 68
    static let backButtonSize: CGFloat = 40
  }

  private let title: String
  private let issuer: String
  private let logoURL: String
  private let backgroundColor: Color?
  private let backgroundImageURL: String
  private let backgroundImage: Image?
  private let localLogo: Image?
  let onBack: () -> Void

  public init(
    title: String,
    issuer: String = "",
    logoURL: String = "",
    backgroundColor: Color?,
    backgroundImageURL: String = "",
    backgroundImage: Image? = nil,
    logo: Image? = nil,
    onBack: @escaping () -> Void
  ) {
    self.title = title
    self.issuer = issuer
    self.logoURL = logoURL
    self.backgroundColor = backgroundColor
    self.backgroundImageURL = backgroundImageURL
    self.backgroundImage = backgroundImage
    self.localLogo = logo
    self.onBack = onBack
  }

  private var hasBackgroundImage: Bool {
    backgroundImage != nil || !backgroundImageURL.isEmpty
  }

  var body: some View {
    if hasBackgroundImage {
      imageLayout
    } else {
      colorLayout
    }
  }

  // MARK: - Image layout: background image fills the header, credential card overlaps the bottom

  private var imageLayout: some View {
    ZStack(alignment: .topLeading) {
      GeometryReader { geometry in
        ZStack(alignment: .bottom) {
          if let backgroundImage {
            backgroundImage
              .resizable()
              .scaledToFill()
              .frame(width: geometry.size.width, height: geometry.size.height)
              .clipped()
          } else {
            remoteBackground(size: geometry.size)
          }

          credentialInfoCard
            .frame(width: geometry.size.width)
        }
      }
      .ignoresSafeArea(edges: .top)

      backButton
    }
  }

  private func remoteBackground(size: CGSize) -> some View {
    AsyncImage(
      url: URL(string: backgroundImageURL),
      transaction: Transaction(animation: .easeInOut(duration: 0.25))
    ) { phase in
      switch phase {
      case .success(let image):
        image
          .resizable()
          .scaledToFill()
      case .empty:
        Color.clear
          .overlay(ProgressView())
      default:
        Color.clear
      }
    }
    .frame(width: size.width, height: size.height)
    .clipped()
  }

  private var backButton: some View {
    Button(action: onBack) {
      Theme.shared.image.arrowBackIcon
        .renderingMode(.template)
        .resizable()
        .scaledToFit()
        .foregroundColor(DSColor.onSurface)
        .frame(width: DSStyle.Sizes.Icons.large, height: DSStyle.Sizes.Icons.large)
        .frame(width: Layout.backButtonSize, height: Layout.backButtonSize)
        .background(DSColor.tertiaryContainer)
        .clipShape(Circle())
        .overlay(Circle().stroke(DSColor.tertiaryOutline, lineWidth: 1))
    }
    .accessibilityIdentifier("headerBackButton")
    .padding([.top, .leading], DSStyle.Spacers.SPACING_MEDIUM)
  }

  private var credentialInfoCard: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: DSStyle.Spacers.SPACING_EXTRA_SMALL) {
        Text(title)
          .font(DSTypography.Body.large)
          .foregroundColor(DSColor.onSurface)
          .accessibilityIdentifier("credentialTitleView")

        if !issuer.isEmpty {
          Text(issuer)
            .font(DSTypography.Body.large)
            .foregroundColor(DSColor.onSurfaceVariant)
        }
      }
      .padding(DSStyle.Spacers.SPACING_MEDIUM)
      .frame(maxWidth: .infinity, alignment: .leading)

      if let localLogo {
        localLogo
          .resizable()
          .scaledToFit()
          .frame(width: Layout.localLogoSize, height: Layout.localLogoSize)
          .padding(.trailing, DSStyle.Spacers.SPACING_MEDIUM)
          .accessibilityHidden(true)
      } else {
        logoPanel
      }
    }
    .frame(height: Layout.cardHeight)
    .background(DSColor.surface)
    .clipShape(RoundedCorner(radius: DSStyle.Sizes.CornerRadius.xLarge1, corners: [.topLeft, .topRight]))
    .overlay(
      RoundedCorner(radius: DSStyle.Sizes.CornerRadius.xLarge1, corners: [.topLeft, .topRight])
        .stroke(DSColor.outlineVariant, lineWidth: 1)
    )
    // Light-grey separator underneath the header card.
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(DSColor.tertiaryContainer)
        .frame(height: 1)
    }
  }

  private var logoPanel: some View {
    (backgroundColor ?? DSColor.colorPID)
      .frame(width: Layout.logoPanelWidth)
      .overlay {
        if !logoURL.isEmpty {
          logo
        }
      }
  }

  private var logo: some View {
    AsyncImage(
      url: URL(string: logoURL),
      transaction: Transaction(animation: .easeInOut(duration: 0.25))
    ) { phase in
      if case .success(let image) = phase {
        image
          .resizable()
          .scaledToFit()
      } else {
        Color.clear
      }
    }
    .frame(maxWidth: Layout.logoMaxWidth, maxHeight: Layout.logoMaxHeight)
    .padding(.horizontal, Layout.logoPadding)
    .padding(.top, Layout.logoTopPadding)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }

  // MARK: - Color layout: solid brand color / PID eagle with title (no background image)

  private var colorLayout: some View {
    VStack {
      HeaderContentView(onBack: onBack)

      Spacer()

      HStack {
        DSTitleLabel(title, color: .white)
        Spacer()
      }
      .padding(.leading, DSStyle.Spacers.SPACING_MEDIUM)
      .padding(.bottom, DSStyle.Spacers.SPACING_LARGE_MEDIUM)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(colorBackground)
    .clipped()
  }

  @ViewBuilder
  private var colorBackground: some View {
    if let backgroundColor {
      backgroundColor
    } else {
      Theme.shared.image.pidCardBackgroundImage
        .resizable()
        .scaledToFill()
    }
  }
}
